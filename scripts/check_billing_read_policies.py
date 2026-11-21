#!/usr/bin/env python3
"""
Fail closed when a billing table can be read without active staff membership.

public.business_subscriptions, public.subscription_payments and
public.subscription_invoices hold financial records. 042_push_subscriptions.sql
gates reads on
    business_id IN (SELECT business_id FROM staff WHERE user_id = auth.uid())
which has no active-status predicate, so a deactivated staff row keeps reading
them. That exact policy shipped, was replaced in 012e810c, reverted at 4c2f8565,
and no migration re-applied the guard.

This checker replays every CREATE/DROP POLICY statement in filename order (the
order scripts/check_migration_apply.py applies them), keeps the final SELECT
surface of the three tables, and requires every non-service-role SELECT policy
to resolve membership through public.get_current_staff() - the helper that
itself fails closed on is_active/active. Pointing the policy at a resolver that
stops filtering inactive staff therefore fails here too.

No database, no network: the check reads the committed migration tree only.

Exit codes: 0 = guarded, 1 = unguarded or unverifiable, 2 = usage/self-test error.
"""

from __future__ import annotations

import argparse
import re
import sys
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
DEFAULT_MIGRATIONS = REPO / "supabase" / "migrations"

BILLING_TABLES = (
    "business_subscriptions",
    "subscription_payments",
    "subscription_invoices",
)
RESOLVER = "get_current_staff"

CREATE_POLICY_RE = re.compile(
    r'CREATE\s+POLICY\s+(?:"([^"]+)"|([A-Za-z_][A-Za-z0-9_]*))\s+ON\s+'
    r'(?:(?:public)\.)?("?)([a-z_][a-z0-9_]*)\3',
    re.IGNORECASE,
)
DROP_POLICY_RE = re.compile(
    r'DROP\s+POLICY\s+(?:IF\s+EXISTS\s+)?(?:"([^"]+)"|([A-Za-z_][A-Za-z0-9_]*))\s+ON\s+'
    r'(?:(?:public)\.)?("?)([a-z_][A-Za-z0-9_]*)\3',
    re.IGNORECASE,
)
ALTER_POLICY_RE = re.compile(r'ALTER\s+POLICY\s', re.IGNORECASE)
CREATE_FUNCTION_RE = re.compile(
    r'CREATE\s+OR\s+REPLACE\s+FUNCTION\s+(?:(?:public)\.)?'
    r'(?:"?get_current_staff"?)\s*\(\s*\)',
    re.IGNORECASE,
)


class Policy:
    def __init__(self, name: str, table: str, body: str, source: str, line: int):
        self.name = name
        self.table = table
        self.body = body
        self.source = source
        self.line = line

    @property
    def is_select_capable(self) -> bool:
        match = re.search(r'\bFOR\s+(SELECT|INSERT|UPDATE|DELETE|ALL)\b', self.body, re.IGNORECASE)
        return match is None or match.group(1).upper() in ("SELECT", "ALL")

    @property
    def is_service_role_only(self) -> bool:
        return re.search(r"jwt\s*\(\s*\)\s*->>\s*'role'", self.body) is not None

    @property
    def uses_active_resolver(self) -> bool:
        return re.search(rf'\b{RESOLVER}\s*\(', self.body) is not None


def statement_end(text: str, start: int) -> int:
    """Index just past the first ';' that ends the statement opened at start."""
    end = text.find(";", start)
    return len(text) if end == -1 else end + 1


def line_of(text: str, index: int) -> int:
    return text.count("\n", 0, index) + 1


def collect_policies(migrations: Path) -> tuple[dict[tuple[str, str], Policy], list[str], list[str]]:
    """Return final (table, policy) state, ALTER POLICY findings, and resolver problems."""
    state: dict[tuple[str, str], Policy] = {}
    findings: list[str] = []
    resolver_problems: list[str] = []
    resolver_definition: tuple[str, str] | None = None

    for path in sorted(migrations.glob("*.sql")):
        text = path.read_text(encoding="utf-8", errors="replace")
        rel = str(path.relative_to(migrations.parent.parent))

        if ALTER_POLICY_RE.search(text):
            findings.append(
                f"{rel}: contains ALTER POLICY, which this checker cannot replay; "
                "a policy mutation it cannot see must not be reported as guarded"
            )

        events: list[tuple[int, str, re.Match[str]]] = []
        for match in DROP_POLICY_RE.finditer(text):
            events.append((match.start(), "drop", match))
        for match in CREATE_POLICY_RE.finditer(text):
            events.append((match.start(), "create", match))
        for _, kind, match in sorted(events, key=lambda event: event[0]):
            name = match.group(1) or match.group(2)
            table = match.group(4).lower()
            if kind == "drop":
                state.pop((table, name.lower()), None)
                continue
            body = text[match.start():statement_end(text, match.start())]
            state[(table, name.lower())] = Policy(name, table, body, rel, line_of(text, match.start()))

        for match in CREATE_FUNCTION_RE.finditer(text):
            resolver_definition = (rel, text[match.start():statement_end(text, match.start())])

    if resolver_definition is None:
        resolver_problems.append(f"public.{RESOLVER}() is never defined in the migration tree")
    else:
        rel, body = resolver_definition
        if not re.search(r'\bis_active\b', body, re.IGNORECASE):
            resolver_problems.append(f"{rel}: public.{RESOLVER}() no longer checks staff.is_active")
        if not re.search(r'\bactive\b(?!_)', body, re.IGNORECASE):
            resolver_problems.append(f"{rel}: public.{RESOLVER}() no longer checks staff.active")

    return state, findings, resolver_problems


def check(migrations: Path) -> list[str]:
    state, findings, resolver_problems = collect_policies(migrations)
    problems = list(findings)
    resolver_used = any(policy.uses_active_resolver for policy in state.values())
    if resolver_used:
        problems.extend(resolver_problems)

    for table in BILLING_TABLES:
        policies = [
            policy
            for (policy_table, _), policy in state.items()
            if policy_table == table and policy.is_select_capable and not policy.is_service_role_only
        ]
        if not policies:
            problems.append(
                f"public.{table}: no SELECT policy remains for authenticated callers; "
                "reads would fail closed, which is safe but not the intended state"
            )
            continue
        for policy in policies:
            if not policy.uses_active_resolver:
                problems.append(
                    f"{policy.source}:{policy.line}: public.{table} policy "
                    f'"{policy.name}" is SELECT-capable and does not resolve membership '
                    f"through public.{RESOLVER}()"
                )
    return problems


def guarded_ddl(tables: tuple[str, ...] = BILLING_TABLES, resolver: bool = True) -> str:
    parts = [f"CREATE TABLE {table} (id uuid, business_id uuid);\n" for table in tables]
    parts += [
        f"CREATE POLICY {table}_select ON public.{table} FOR SELECT TO authenticated\n"
        f"  USING (EXISTS (SELECT 1 FROM public.get_current_staff() cs\n"
        f"                 WHERE cs.business_id = {table}.business_id));\n"
        for table in tables
    ]
    if resolver:
        parts.append(
            "CREATE OR REPLACE FUNCTION public.get_current_staff()\n"
            "RETURNS TABLE(id uuid, business_id uuid, role text)\n"
            "LANGUAGE sql AS $$ SELECT s.id, s.business_id, s.role FROM staff s\n"
            "  WHERE s.user_id = auth.uid()\n"
            "    AND COALESCE(s.is_active, true) AND COALESCE(s.active, true) $$;\n"
        )
    return "".join(parts)


SELF_TEST_FIXTURES: dict[str, tuple[dict[str, str], int]] = {
    "legacy user_id-only policy (the shipped defect)": (
        {
            "001_billing.sql": "".join(
                f"CREATE TABLE {table} (id uuid, business_id uuid);\n"
                f'CREATE POLICY "Staff can read own {table}" ON public.{table} FOR SELECT\n'
                "  USING (business_id IN (SELECT business_id FROM staff WHERE user_id = auth.uid()));\n"
                for table in BILLING_TABLES
            )
        },
        1,
    ),
    "guarded policies on all three tables": (
        {"001_billing.sql": guarded_ddl()},
        0,
    ),
    "one table left on the legacy policy": (
        {
            "001_billing.sql": guarded_ddl(tables=("business_subscriptions", "subscription_payments"))
            + "CREATE TABLE subscription_invoices (id uuid, business_id uuid);\n"
            'CREATE POLICY "Staff can read own invoices" ON public.subscription_invoices FOR SELECT\n'
            "  USING (business_id IN (SELECT business_id FROM staff WHERE user_id = auth.uid()));\n"
        },
        1,
    ),
    "guard applied then reverted by a later migration": (
        {
            "001_billing.sql": guarded_ddl(),
            "999_revert.sql": "".join(
                f"DROP POLICY {table}_select ON public.{table};\n"
                f"CREATE POLICY {table}_select ON public.{table} FOR SELECT\n"
                "  USING (business_id IN (SELECT business_id FROM staff WHERE user_id = auth.uid()));\n"
                for table in BILLING_TABLES
            ),
        },
        1,
    ),
    "resolver stops filtering inactive staff": (
        {
            "001_billing.sql": guarded_ddl(resolver=False)
            + "CREATE OR REPLACE FUNCTION public.get_current_staff()\n"
            "RETURNS TABLE(id uuid, business_id uuid, role text)\n"
            "LANGUAGE sql AS $$ SELECT s.id, s.business_id, s.role FROM staff s\n"
            "  WHERE s.user_id = auth.uid() $$;\n"
        },
        1,
    ),
    "ALTER POLICY the checker cannot replay": (
        {
            "001_billing.sql": guarded_ddl()
            + "ALTER POLICY business_subscriptions_select ON public.business_subscriptions\n"
            "  USING (true);\n"
        },
        1,
    ),
}


def run_self_test() -> int:
    failures = 0
    for label, (files, expected) in SELF_TEST_FIXTURES.items():
        with tempfile.TemporaryDirectory() as tmp:
            migrations = Path(tmp) / "supabase" / "migrations"
            migrations.mkdir(parents=True)
            for name, content in files.items():
                (migrations / name).write_text(content, encoding="utf-8")
            problems = check(migrations)
        actual = 1 if problems else 0
        verdict = "ok" if actual == expected else "WRONG"
        print(f"[{verdict}] {label}: expected exit {expected}, got {actual}")
        if actual != expected:
            failures += 1
            for problem in problems:
                print(f"    {problem}")
    print(f"self-test: {len(SELF_TEST_FIXTURES) - failures}/{len(SELF_TEST_FIXTURES)} fixtures behaved")
    return 0 if failures == 0 else 2


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--migrations-dir", type=Path, default=DEFAULT_MIGRATIONS)
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args(argv)

    if args.self_test:
        return run_self_test()

    if not args.migrations_dir.is_dir():
        print(f"No migrations directory at {args.migrations_dir}", file=sys.stderr)
        return 2

    problems = check(args.migrations_dir)
    if problems:
        print("Billing read policies are not bound to active staff membership:")
        for problem in problems:
            print(f"  - {problem}")
        return 1

    print("Billing read policies resolve membership through public.get_current_staff()")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
