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
    r'(?:(?:"public"|public)\s*\.\s*)?("?)([a-z_][a-z0-9_]*)\3',
    re.IGNORECASE,
)
DROP_POLICY_RE = re.compile(
    r'DROP\s+POLICY\s+(?:IF\s+EXISTS\s+)?(?:"([^"]+)"|([A-Za-z_][A-Za-z0-9_]*))\s+ON\s+'
    r'(?:(?:"public"|public)\s*\.\s*)?("?)([a-z_][A-Za-z0-9_]*)\3',
    re.IGNORECASE,
)
ALTER_POLICY_RE = re.compile(r'ALTER\s+POLICY\s', re.IGNORECASE)
RLS_RE = re.compile(
    r'\bALTER\s+TABLE\s+(?:IF\s+EXISTS\s+)?(?:ONLY\s+)?(?:(?:"public"|public)\s*\.\s*)?"?([a-z_][a-z0-9_]*)"?\s+(ENABLE|DISABLE)\s+ROW\s+LEVEL\s+SECURITY\b',
    re.IGNORECASE,
)
CREATE_FUNCTION_RE = re.compile(
    r'\bCREATE\s+(?:OR\s+REPLACE\s+)?FUNCTION\s+(?:(?:"public"|public)\s*\.\s*)?'
    r'"?get_current_staff"?\s*\(\s*\)',
    re.IGNORECASE,
)

UNSUPPORTED_RESOLVER_DDL_RE = re.compile(
    r'\b(?:ALTER\s+FUNCTION\s+|DROP\s+FUNCTION\s+(?:IF\s+EXISTS\s+)?)(?:(?:"public"|public)\s*\.\s*)?'
    r'"?get_current_staff"?\s*\(',
    re.IGNORECASE,
)
UNSUPPORTED_BILLING_TABLE_DDL_RE = re.compile(
    r'\bDROP\s+TABLE\b[^;]*\b(business_subscriptions|subscription_payments|subscription_invoices)\b'
    r'|\bALTER\s+TABLE\s+(?:IF\s+EXISTS\s+)?(?:ONLY\s+)?(?:(?:"public"|public)\s*\.\s*)?'
    r'"?(business_subscriptions|subscription_payments|subscription_invoices)"?\s+'
    r'(?:RENAME(?:\s+COLUMN)?\b|SET\s+SCHEMA\b|OWNER\s+TO\b|NO\s+FORCE\s+ROW\s+LEVEL\s+SECURITY\b|DROP\s+COLUMN\s+(?:IF\s+EXISTS\s+)?"?business_id"?(?=\s|;))',
    re.IGNORECASE,
)



def _is_escape_string(text: str, quote_index: int) -> bool:
    """Return whether a quote is prefixed by a standalone E/e string marker."""
    prefix = quote_index - 1
    return (
        prefix >= 0
        and text[prefix] in "Ee"
        and (prefix == 0 or not (text[prefix - 1].isalnum() or text[prefix - 1] == "_"))
    )


def strip_sql_comments(text: str) -> str:
    """Remove SQL comments outside quoted strings while preserving line positions."""
    out: list[str] = []
    i = 0
    state = "normal"
    block_depth = 0
    escape_string = False
    while i < len(text):
        if state == "normal":
            if text.startswith("--", i):
                out.extend((" ", " "))
                i += 2
                state = "line"
            elif text.startswith("/*", i):
                out.extend((" ", " "))
                i += 2
                state = "block"
                block_depth = 1
            elif text[i] == "'":
                escape_string = _is_escape_string(text, i)
                out.append(text[i])
                i += 1
                state = "single"
            elif text[i] == '"':
                out.append(text[i])
                i += 1
                state = "double"
            else:
                out.append(text[i])
                i += 1
        elif state == "line":
            if text[i] == "\n":
                out.append("\n")
                state = "normal"
            else:
                out.append(" ")
            i += 1
        elif state == "block":
            if text.startswith("/*", i):
                out.extend((" ", " "))
                i += 2
                block_depth += 1
            elif text.startswith("*/", i):
                out.extend((" ", " "))
                i += 2
                block_depth -= 1
                if block_depth == 0:
                    state = "normal"
            else:
                out.append("\n" if text[i] == "\n" else " ")
                i += 1
        elif state == "single":
            char = text[i]
            out.append(char)
            if escape_string and char == "\\" and i + 1 < len(text):
                out.append(text[i + 1])
                i += 2
            elif char == "'" and i + 1 < len(text) and text[i + 1] == "'":
                out.append("'")
                i += 2
            elif char == "'":
                i += 1
                state = "normal"
            else:
                i += 1
        elif state == "double":
            char = text[i]
            out.append(char)
            if char == '"' and i + 1 < len(text) and text[i + 1] == '"':
                out.append('"')
                i += 2
            elif char == '"':
                i += 1
                state = "normal"
            else:
                i += 1
    return "".join(out)


def mask_sql_string_literals(text: str, preserve_literals: set[str] | None = None) -> str:
    """Mask single-quoted SQL literals without changing offsets or line numbers."""
    preserve = preserve_literals or set()
    out = list(text)
    i = 0
    while i < len(text):
        if text[i] != "'":
            i += 1
            continue
        escape_string = _is_escape_string(text, i)
        start = i
        i += 1
        while i < len(text):
            char = text[i]
            if escape_string and char == "\\" and i + 1 < len(text):
                i += 2
            elif char == "'" and i + 1 < len(text) and text[i + 1] == "'":
                i += 2
            elif char == "'":
                i += 1
                break
            else:
                i += 1
        if text[start:i] not in preserve:
            for j in range(start, i):
                if out[j] not in {"\n", "\r"}:
                    out[j] = " "
    return "".join(out)



class Policy:
    def __init__(self, name: str, table: str, body: str, source: str, line: int):
        self.name = name
        self.table = table
        self.body = body
        self.source = source
        self.line = line

    @property
    def roles(self) -> set[str]:
        masked_body = mask_sql_string_literals(self.body)
        match = re.search(
            r"\bTO\s+(.+?)\s+(?=USING\b|WITH\s+CHECK\b)",
            masked_body,
            re.IGNORECASE | re.DOTALL,
        )
        if match is None:
            return {"public"}
        roles = {
            role.strip().strip('"').lower()
            for role in match.group(1).split(",")
            if role.strip()
        }
        return roles or {"public"}

    @property
    def applies_to_authenticated(self) -> bool:
        return (
            "public" in self.roles
            or "authenticated" in self.roles
            or "current_user" in self.roles
            or "current_role" in self.roles
        )

    @property
    def is_service_role_only(self) -> bool:
        if self.roles == {"service_role"}:
            return True
        if self.roles != {"public"}:
            return False
        service_body = mask_sql_string_literals(
            self.body, preserve_literals={"'role'", "'service_role'"}
        )
        service_role_predicate = (
            r"auth\s*\.\s*jwt\s*\(\s*\)\s*->>\s*'role'\s*=\s*'service_role'"
        )
        using_is_service_role = re.search(
            rf"\bUSING\s*\(\s*{service_role_predicate}\s*\)",
            service_body,
            re.IGNORECASE,
        ) is not None
        if not using_is_service_role:
            return False
        has_explicit_check = re.search(
            r"\bWITH\s+CHECK\b", mask_sql_string_literals(self.body), re.IGNORECASE
        ) is not None
        return not has_explicit_check or re.search(
            rf"\bWITH\s+CHECK\s*\(\s*{service_role_predicate}\s*\)",
            service_body,
            re.IGNORECASE,
        ) is not None

    @property
    def command(self) -> str:
        masked_body = mask_sql_string_literals(self.body)
        match = re.search(
            r"\bFOR\s+(SELECT|INSERT|UPDATE|DELETE|ALL)\b",
            masked_body,
            re.IGNORECASE,
        )
        return "ALL" if match is None else match.group(1).upper()

    @property
    def is_select_capable(self) -> bool:
        return self.command in ("SELECT", "ALL")

    @property
    def is_all_command(self) -> bool:
        return self.command == "ALL"

    @property
    def uses_active_resolver(self) -> bool:
        masked_body = mask_sql_string_literals(self.body)
        using_clause = re.search(
            r"\bUSING\s*\((.*)\)",
            masked_body,
            re.IGNORECASE | re.DOTALL,
        )
        if using_clause is None:
            return False
        using_expression = using_clause.group(1)
        if re.search(r"\bOR\b", using_expression, re.IGNORECASE):
            return False
        resolver_source = re.search(
            rf"\bFROM\s+public\s*\.\s*{RESOLVER}\s*\(\s*\)\s+(?:AS\s+)?\"?([a-z_][a-z0-9_]*)\"?",
            using_expression,
            re.IGNORECASE,
        )
        if resolver_source is None:
            return False
        resolver_alias = re.escape(resolver_source.group(1))
        row_business = rf"(?:public\s*\.\s*)?{re.escape(self.table)}\s*\.business_id"
        resolver_business = rf"{resolver_alias}\s*\.business_id"
        return (
            re.search(rf"\b{resolver_business}\s*=\s*{row_business}\b", using_expression, re.IGNORECASE) is not None
            or re.search(rf"\b{row_business}\s*=\s*{resolver_business}\b", using_expression, re.IGNORECASE) is not None
        )

def statement_end(text: str, start: int) -> int:
    """Find the statement terminator outside single-quoted string literals."""
    end = mask_sql_string_literals(text).find(";", start)
    return len(text) if end == -1 else end + 1


def function_definition_end(text: str, start: int) -> int:
    """Find the semicolon after a dollar-quoted function body."""
    masked = mask_sql_string_literals(text)
    header = re.search(r"\bAS\s+(\$[A-Za-z_0-9]*\$)", masked[start:], re.IGNORECASE)
    if header is None:
        return statement_end(text, start)
    tag = header.group(1)
    body_start = start + header.end()
    closing = masked.find(tag, body_start)
    if closing == -1:
        return len(text)
    end = masked.find(";", closing + len(tag))
    return len(text) if end == -1 else end + 1

def line_of(text: str, index: int) -> int:
    return text.count("\n", 0, index) + 1


def dollar_quoted_body(text: str, start: int) -> str:
    """Return the executable SQL between a function's AS $tag$ delimiters."""
    header = re.search(r"\bAS\s+(\$[A-Za-z_0-9]*\$)", text[start:], re.IGNORECASE)
    if header is None:
        return ""
    tag = header.group(1)
    body_start = start + header.end()
    closing = text.find(tag, body_start)
    return text[body_start:closing] if closing != -1 else text[body_start:]


def collect_policies(migrations: Path) -> tuple[dict[tuple[str, str], Policy], list[str], list[str], dict[str, tuple[bool, str, int]]]:
    """Return final (table, policy) state, ALTER POLICY findings, and resolver problems."""
    state: dict[tuple[str, str], Policy] = {}
    findings: list[str] = []
    resolver_problems: list[str] = []
    resolver_definition: tuple[str, str] | None = None
    rls_state: dict[str, tuple[bool, str, int]] = {}

    for path in sorted(migrations.glob("*.sql")):
        text = strip_sql_comments(path.read_text(encoding="utf-8", errors="replace"))
        scan_text = mask_sql_string_literals(text)
        rel = str(path.relative_to(migrations.parent.parent))

        if UNSUPPORTED_RESOLVER_DDL_RE.search(scan_text):
            findings.append(
                f"{rel}: alters or drops public.{RESOLVER}(); "
                "resolver security attributes must be verified from its final definition"
            )
        if UNSUPPORTED_BILLING_TABLE_DDL_RE.search(scan_text):
            findings.append(
                f"{rel}: renames, drops, or changes ownership/RLS enforcement for a billing table; "
                "this checker cannot safely replay that DDL"
            )

        for match in RLS_RE.finditer(scan_text):
            table = match.group(1).lower()
            enabled = match.group(2).upper() == "ENABLE"
            rls_state[table] = (enabled, rel, line_of(text, match.start()))

        if ALTER_POLICY_RE.search(scan_text):
            findings.append(
                f"{rel}: contains ALTER POLICY, which this checker cannot replay; "
                "a policy mutation it cannot see must not be reported as guarded"
            )

        events: list[tuple[int, str, re.Match[str]]] = []
        for match in DROP_POLICY_RE.finditer(scan_text):
            events.append((match.start(), "drop", match))
        for match in CREATE_POLICY_RE.finditer(scan_text):
            events.append((match.start(), "create", match))
        for _, kind, match in sorted(events, key=lambda event: event[0]):
            name = match.group(1) or match.group(2)
            table = match.group(4).lower()
            if kind == "drop":
                state.pop((table, name.lower()), None)
                continue
            body = text[match.start():statement_end(text, match.start())]
            state[(table, name.lower())] = Policy(name, table, body, rel, line_of(text, match.start()))

        for match in CREATE_FUNCTION_RE.finditer(scan_text):
            resolver_definition = (
                rel,
                text[match.start():function_definition_end(text, match.start())],
            )

    if resolver_definition is None:
        resolver_problems.append(f"public.{RESOLVER}() is never defined in the migration tree")
    else:
        rel, body = resolver_definition
        body_scan = mask_sql_string_literals(
            body,
            preserve_literals={"'public'", "'extensions'", "'auth'", "'storage'", "'pg_temp'"},
        )
        if re.search(r"\bSECURITY\s+DEFINER\b", body_scan, re.IGNORECASE) is None:
            resolver_problems.append(f"{rel}: public.{RESOLVER}() must remain SECURITY DEFINER")
        if re.search(
            r"\bSET\s+search_path\s+(?:TO|=)\s*'public'\s*,\s*'extensions'\s*,\s*'auth'\s*,\s*'storage'\s*,\s*'pg_temp'",
            body_scan,
            re.IGNORECASE,
        ) is None:
            resolver_problems.append(f"{rel}: public.{RESOLVER}() must pin its SECURITY DEFINER search_path")
        where_match = re.search(r"\bWHERE\b([\s\S]*?)(?:;|\$[A-Za-z_0-9]*\$)", body_scan, re.IGNORECASE)
        where_expression = where_match.group(1) if where_match is not None else ""
        if where_match is None:
            resolver_problems.append(f"{rel}: public.{RESOLVER}() must contain a caller-scoped WHERE clause")
        logic_scan = dollar_quoted_body(body_scan, 0) or where_expression
        if re.search(r"\bOR\b", logic_scan, re.IGNORECASE):
            resolver_problems.append(f"{rel}: public.{RESOLVER}() active-membership logic must not contain OR")

        identity = re.search(
            r"\b([a-z_][a-z0-9_]*)\s*\.\s*user_id\s*=\s*auth\s*\.\s*uid\s*\(\s*\)",
            where_expression,
            re.IGNORECASE,
        )
        staff_alias = None
        if identity is None:
            resolver_problems.append(f"{rel}: public.{RESOLVER}() no longer binds staff.user_id to auth.uid() in its WHERE clause")
        else:
            staff_alias = re.escape(identity.group(1))
            for column in ("is_active", "active"):
                if re.search(
                    rf"\bAND\s+COALESCE\s*\(\s*{staff_alias}\s*\.\s*{column}\s*,\s*true\s*\)",
                    where_expression,
                    re.IGNORECASE,
                ) is None:
                    resolver_problems.append(
                        f"{rel}: public.{RESOLVER}() no longer requires staff.{column} to be active in the caller-scoped WHERE clause"
                    )

        if staff_alias is not None:
            source = re.search(
                rf"\bFROM\s+public\s*\.\s*staff\s+(?:AS\s+)?{staff_alias}\b",
                body_scan,
                re.IGNORECASE,
            )
            if source is None:
                resolver_problems.append(
                    f"{rel}: public.{RESOLVER}() must read from public.staff using the caller-identity alias"
                )
            projection = re.search(
                rf"\bSELECT\s+{staff_alias}\s*\.\s*id\s*,\s*"
                rf"{staff_alias}\s*\.\s*business_id\s*,\s*"
                rf"{staff_alias}\s*\.\s*role\s+\bFROM\b",
                body_scan,
                re.IGNORECASE,
            )
            if projection is None:
                resolver_problems.append(
                    f"{rel}: public.{RESOLVER}() must return id, business_id and role from the same public.staff alias"
                )

    return state, findings, resolver_problems, rls_state



def check(migrations: Path) -> list[str]:
    state, findings, resolver_problems, rls_state = collect_policies(migrations)
    problems = list(findings)
    problems.extend(resolver_problems)

    for table in BILLING_TABLES:
        rls = rls_state.get(table)
        if rls is None:
            problems.append(f"public.{table}: RLS state is not established by the migration tree")
        elif not rls[0]:
            problems.append(f"{rls[1]}:{rls[2]}: public.{table} has ROW LEVEL SECURITY disabled")

        policies = [
            policy
            for (policy_table, _), policy in state.items()
            if policy_table == table and policy.is_select_capable and not policy.is_service_role_only
        ]
        authenticated_policies = [policy for policy in policies if policy.applies_to_authenticated]
        if not authenticated_policies:
            problems.append(
                f"public.{table}: no SELECT policy remains for authenticated callers; "
                "reads would fail closed, which is safe but not the intended state"
            )
            continue

        for policy in policies:
            if policy.is_all_command and policy.applies_to_authenticated:
                problems.append(
                    f"{policy.source}:{policy.line}: public.{table} policy "
                    f'"{policy.name}" applies FOR ALL to authenticated callers; '
                    "billing browser access must be read-only"
                )
            if not policy.uses_active_resolver:
                problems.append(
                    f"{policy.source}:{policy.line}: public.{table} policy "
                    f'"{policy.name}" is SELECT-capable and does not bind the row business_id '
                    f"to public.{RESOLVER}()"
                )
    return problems



def guarded_ddl(tables: tuple[str, ...] = BILLING_TABLES, roles: str = "authenticated") -> str:
    parts = [f"CREATE TABLE {table} (id uuid, business_id uuid);\n" for table in tables]
    parts += [f"ALTER TABLE public.{table} ENABLE ROW LEVEL SECURITY;\n" for table in tables]
    parts += [
        f"CREATE POLICY {table}_select ON public.{table} FOR SELECT TO {roles}\n"
        f"  USING (EXISTS (SELECT 1 FROM public.get_current_staff() cs\n"
        f"                 WHERE cs.business_id = {table}.business_id));\n"
        for table in tables
    ]
    parts.append(
        "CREATE OR REPLACE FUNCTION public.get_current_staff()\n"
        "RETURNS TABLE(id uuid, business_id uuid, role text)\n"
        "LANGUAGE sql SECURITY DEFINER\n"
        "SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'\n"
        "AS $fn$ SELECT s.id, s.business_id, s.role FROM public.staff s\n"
        "  WHERE s.user_id = auth.uid()\n"
        "    AND COALESCE(s.is_active, true) AND COALESCE(s.active, true) $fn$;\n"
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
            + 'CREATE POLICY "Staff can read own invoices" ON public.subscription_invoices FOR SELECT\n'
            + "  USING (business_id IN (SELECT business_id FROM staff WHERE user_id = auth.uid()));\n"
        },
        1,
    ),
    "guard applied then reverted by a later migration": (
        {
            "001_billing.sql": guarded_ddl(),
            "999_revert.sql": "".join(
                f"DROP POLICY {table}_select ON public.{table};\n"
                f"CREATE POLICY {table}_select ON public.{table} FOR SELECT TO authenticated\n"
                "  USING (business_id IN (SELECT business_id FROM staff WHERE user_id = auth.uid()));\n"
                for table in BILLING_TABLES
            ),
        },
        1,
    ),
    "resolver stops filtering inactive staff": (
        {
            "001_billing.sql": guarded_ddl().replace(
                "AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)",
                "",
            ),
        },
        1,
    ),
    "resolver must remain SECURITY DEFINER": (
        {
            "001_billing.sql": guarded_ddl().replace(
                "SECURITY DEFINER",
                "SECURITY INVOKER",
            ),
        },
        1,
    ),
    "resolver must pin SECURITY DEFINER search_path": (
        {
            "001_billing.sql": guarded_ddl().replace(
                "SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'",
                "",
            ),
        },
        1,
    ),
    "resolver no longer binds the caller identity": (
        {
            "001_billing.sql": guarded_ddl().replace(
                "WHERE s.user_id = auth.uid()",
                "WHERE true",
            ),
        },
        1,
    ),
    "resolver active flags must be conjunctive": (
        {
            "001_billing.sql": guarded_ddl().replace(
                "AND COALESCE(s.is_active, true)",
                "OR COALESCE(s.is_active, true)",
            ),
        },
        1,
    ),
    "resolver alias must be the source used to bind the row": (
        {
            "001_billing.sql": guarded_ddl()
            + "CREATE POLICY wrong_alias ON public.business_subscriptions FOR SELECT TO authenticated\n"
            + "  USING (EXISTS (SELECT 1 FROM public.get_current_staff() cs WHERE other.business_id = business_subscriptions.business_id));\n"
        },
        1,
    ),
    "ALTER POLICY the checker cannot replay": (
        {
            "001_billing.sql": guarded_ddl()
            + "ALTER POLICY business_subscriptions_select ON public.business_subscriptions\n"
            + "  USING (true);\n"
        },
        1,
    ),
    "authenticated JWT role predicate is not service-role-only": (
        {
            "001_billing.sql": guarded_ddl()
            + "CREATE POLICY authenticated_role_only ON public.business_subscriptions FOR SELECT TO authenticated\n"
            + "  USING (auth.jwt() ->> 'role' = 'authenticated');\n"
        },
        1,
    ),
    "resolver call must bind the billing row": (
        {
            "001_billing.sql": guarded_ddl()
            + "CREATE POLICY unrelated_resolver ON public.business_subscriptions FOR SELECT TO authenticated\n"
            + "  USING (EXISTS (SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = cs.business_id));\n"
        },
        1,
    ),
    "authenticated FOR ALL policy cannot grant billing writes": (
        {
            "001_billing.sql": guarded_ddl()
            + "CREATE POLICY authenticated_all ON public.business_subscriptions FOR ALL TO authenticated\n"
            + "  USING (EXISTS (SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = business_subscriptions.business_id));\n"
        },
        1,
    ),
    "CURRENT_USER and CURRENT_ROLE cannot bypass the FOR ALL write guard": (
        {
            "001_billing.sql": guarded_ddl()
            + "CREATE POLICY current_user_all ON public.business_subscriptions FOR ALL TO CURRENT_USER\n"
            + "  USING (EXISTS (SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = business_subscriptions.business_id));\n"
            + "CREATE POLICY current_role_all ON public.subscription_payments FOR ALL TO CURRENT_ROLE\n"
            + "  USING (EXISTS (SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = subscription_payments.business_id));\n"
        },
        1,
    ),
    "service-role USING cannot excuse a permissive PUBLIC write check": (
        {
            "001_billing.sql": guarded_ddl()
            + "CREATE POLICY service_role_public_check ON public.business_subscriptions FOR ALL TO PUBLIC\n"
            + "  USING (auth.jwt() ->> 'role' = 'service_role') WITH CHECK (true);\n"
        },
        1,
    ),
    "billing table RLS disabled after guarded policies": (
        {
            "001_billing.sql": guarded_ddl()
            + "ALTER TABLE public.business_subscriptions DISABLE ROW LEVEL SECURITY;\n"
        },
        1,
    ),
    "quoted public schema cannot hide a permissive policy replacement": (
        {
            "001_billing.sql": guarded_ddl()
            + 'DROP POLICY business_subscriptions_select ON "public"."business_subscriptions";\n'
            + 'CREATE POLICY business_subscriptions_select ON "public"."business_subscriptions" FOR SELECT TO authenticated\n'
            + "  USING (true);\n"
        },
        1,
    ),
    "quoted public schema cannot hide disabled billing RLS": (
        {
            "001_billing.sql": guarded_ddl()
            + 'ALTER TABLE "public"."business_subscriptions" DISABLE ROW LEVEL SECURITY;\n'
        },
        1,
    ),
    "quoted public schema cannot hide resolver replacement": (
        {
            "001_billing.sql": guarded_ddl()
            + 'CREATE OR REPLACE FUNCTION "public"."get_current_staff"()\n'
            + "RETURNS TABLE(id uuid, business_id uuid, role text)\n"
            + "LANGUAGE sql AS 'SELECT s.id, s.business_id, s.role FROM staff s WHERE s.user_id = auth.uid()';\n"
        },
        1,
    ),
    "service-role-only management policy is exempt": (
        {
            "001_billing.sql": guarded_ddl()
            + "CREATE POLICY service_role_manage ON public.business_subscriptions FOR ALL\n"
            + "  USING (auth.jwt() ->> 'role' = 'service_role');\n"
        },
        0,
    ),
    "commented-out policy is ignored": (
        {
            "001_billing.sql": guarded_ddl()
            + "-- CREATE POLICY fake_open_policy ON public.business_subscriptions FOR SELECT USING (true);\n"
        },
        0,
    ),
    "resolver must source the identity row from public.staff": (
        {
            "001_billing.sql": guarded_ddl().replace(
                "FROM public.staff s",
                "FROM public.shadow_staff s",
            ),
        },
        1,
    ),
    "resolver must project authorization fields from the identity alias": (
        {
            "001_billing.sql": guarded_ddl().replace(
                "SELECT s.id, s.business_id, s.role",
                "SELECT other.id, other.business_id, other.role",
            ),
        },
        1,
    ),
    "resolver OR branch cannot bypass active membership": (
        {
            "001_billing.sql": guarded_ddl().replace(
                "AND COALESCE(s.active, true) $fn$",
                "AND COALESCE(s.active, true) OR true $fn$",
            ),
        },
        1,
    ),
    "billing SELECT policy OR branch cannot bypass membership": (
        {
            "001_billing.sql": guarded_ddl()
            + "CREATE POLICY bypass_or ON public.business_subscriptions FOR SELECT TO authenticated\n"
            + "  USING (EXISTS (SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = business_subscriptions.business_id) OR true);\n"
        },
        1,
    ),

    "resolver OR branch cannot hide after semicolon inside string": (
        {
            "001_billing.sql": guarded_ddl().replace(
                "AND COALESCE(s.active, true) $fn$",
                "AND s.role = 'receipt;marker' OR true AND COALESCE(s.active, true) $fn$",
            ),
        },
        1,
    ),
    "resolver OR branch cannot hide after comment marker inside string": (
        {
            "001_billing.sql": guarded_ddl().replace(
                "AND COALESCE(s.active, true) $fn$",
                "AND s.role = 'receipt--marker' OR true AND COALESCE(s.active, true) $fn$",
            ),
        },
        1,
    ),
    "quoted resolver call cannot spoof policy membership": (
        {
            "001_billing.sql": guarded_ddl().replace(
                "USING (EXISTS (SELECT 1 FROM public.get_current_staff() cs",
                "USING ('public.get_current_staff() cs'",
            ),
        },
        1,
    ),
    "resolver SECURITY DEFINER can not be changed by ALTER FUNCTION": (
        {
            "001_billing.sql": guarded_ddl()
            + "ALTER FUNCTION public.get_current_staff() SECURITY INVOKER;\n"
        },
        1,
    ),
    "resolver search_path can not be changed by ALTER FUNCTION": (
        {
            "001_billing.sql": guarded_ddl()
            + "ALTER FUNCTION public.get_current_staff() RESET search_path;\n"
        },
        1,
    ),
    "resolver can not be dropped after guarded policies": (
        {
            "001_billing.sql": guarded_ddl()
            + "DROP FUNCTION public.get_current_staff();\n"
        },
        1,
    ),
    "billing table can not be renamed after guarded policies": (
        {
            "001_billing.sql": guarded_ddl()
            + "ALTER TABLE public.business_subscriptions RENAME TO old_subscriptions;\n"
        },
        1,
    ),
    "billing table ownership can not bypass RLS": (
        {
            "001_billing.sql": guarded_ddl()
            + "ALTER TABLE public.subscription_invoices OWNER TO authenticated;\n"
        },
        1,
    ),
    "billing table can not be moved out of public schema": (
        {
            "001_billing.sql": guarded_ddl()
            + "ALTER TABLE public.business_subscriptions SET SCHEMA archive;\n"
        },
        1,
    ),
    "billing row business key can not be renamed": (
        {
            "001_billing.sql": guarded_ddl()
            + "ALTER TABLE public.business_subscriptions RENAME COLUMN business_id TO tenant_id;\n"
        },
        1,
    ),
    "billing table can not be dropped with ONLY": (
        {
            "001_billing.sql": guarded_ddl()
            + "DROP TABLE ONLY public.business_subscriptions;\n"
        },
        1,
    ),
    "billing table rename with IF EXISTS is rejected": (
        {
            "001_billing.sql": guarded_ddl()
            + "ALTER TABLE IF EXISTS public.business_subscriptions RENAME TO old_subscriptions;\n"
        },
        1,
    ),
    "billing table move with IF EXISTS is rejected": (
        {
            "001_billing.sql": guarded_ddl()
            + "ALTER TABLE IF EXISTS public.subscription_payments SET SCHEMA archive;\n"
        },
        1,
    ),
    "multi-table DROP cannot hide billing table in later position": (
        {
            "001_billing.sql": guarded_ddl()
            + "DROP TABLE public.unrelated_table, public.subscription_invoices;\n"
        },
        1,
    ),
    "billing table drop with IF EXISTS and ONLY is rejected": (
        {
            "001_billing.sql": guarded_ddl()
            + "DROP TABLE IF EXISTS ONLY public.subscription_payments;\n"
        },
        1,
    ),
    "anonymous SELECT policy cannot bypass billing membership": (
        {
            "001_billing.sql": guarded_ddl()
            + "CREATE POLICY anonymous_billing_read ON public.business_subscriptions FOR SELECT TO anon USING (true);\n"
        },
        1,
    ),
    "billing RLS cannot be disabled with IF EXISTS": (
        {
            "001_billing.sql": guarded_ddl()
            + "ALTER TABLE IF EXISTS public.business_subscriptions DISABLE ROW LEVEL SECURITY;\n"
        },
        1,
    ),
    "billing RLS cannot be made non-forced": (
        {
            "001_billing.sql": guarded_ddl()
            + "ALTER TABLE public.subscription_payments NO FORCE ROW LEVEL SECURITY;\n"
        },
        1,
    ),
    "billing table cannot hide in a multi-table IF EXISTS drop": (
        {
            "001_billing.sql": guarded_ddl()
            + "DROP TABLE IF EXISTS public.unrelated_table, public.subscription_invoices;\n"
        },
        1,
    ),
    "billing tenant key cannot be dropped with CASCADE": (
        {
            "001_billing.sql": guarded_ddl()
            + "ALTER TABLE public.business_subscriptions DROP COLUMN business_id CASCADE;\n"
        },
        1,
    ),
    "resolver can not be dropped with IF EXISTS": (
        {
            "001_billing.sql": guarded_ddl()
            + "DROP FUNCTION IF EXISTS public.get_current_staff();\n"
        },
        1,
    ),
    "additional guarded authenticated billing SELECT policy is accepted": (
        {
            "001_billing.sql": guarded_ddl()
            + "CREATE POLICY billing_audit_read ON public.business_subscriptions FOR SELECT TO authenticated "
            + "USING (EXISTS (SELECT 1 FROM public.get_current_staff() AS extra_staff "
            + "WHERE extra_staff.business_id = business_subscriptions.business_id));\n"
        },
        0,
    )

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

    print("Billing read policies bind every billing SELECT policy to active staff membership")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
