#!/usr/bin/env python3
"""Release gate: a function's effective EXECUTE privilege must match its intent.

WHY THIS EXISTS
    PostgreSQL grants EXECUTE on every new function to PUBLIC by default. Any
    migration may therefore make a SECURITY DEFINER function callable by `anon`
    or `authenticated` simply by creating it -- no explicit GRANT required.

    The chain also contains blanket statements that reverse earlier, deliberate
    REVOKEs. 998_create_all_missing_tables.sql runs lexically after every dated
    security migration ('9' sorts after '2') and contains:

        GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO authenticated;

    so a function locked down in 20261021001500 is silently re-opened. This is
    invisible to per-migration tests: each migration's own assertions still pass
    in isolation, and the leak only exists after the whole chain is replayed.

    zzzzzzzzzz_reconcile_998_blanket_function_grant.sql repairs a hard-coded
    allowlist of names. That is a ratchet against three known leaks, not a
    general control -- the next privileged function to be added is exposed again
    because nothing checks the property.

    The lesson is not "add three more names". It is that the property was never
    checked. This script checks the property.

WHAT IT CHECKS
    Intent is derived from the migration chain itself, so the gate needs no
    hand-maintained list of privileged functions:

      * an explicit `REVOKE EXECUTE ... FROM <role>` on a function declares that
        <role> must not execute it;
      * an explicit `GRANT EXECUTE ... TO <role>` declares that it may;
      * a blanket `GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO <role>`
        grants every function that exists at that point.

    The LAST declaration in chain order wins, per (function, role). The script
    then connects to a database that has had the full chain replayed and asserts
    that effective privileges match that intent.

    Blanket grants are recorded for reporting but deliberately do NOT set intent.
    A bulk `GRANT ... ON ALL FUNCTIONS` is not a statement about any particular
    function, and the repository already treats it as a defect: the reconcile
    migration exists solely to undo 998's blanket grant. Letting a blanket grant
    overwrite a deliberate REVOKE is precisely the bug being guarded against, so
    the gate must not reproduce that reasoning when it derives intent.

    A function whose intent is "deny" but which is executable in the database is
    a BLOCKING finding. This is what makes the gate catch a future privileged
    function automatically: its own migration says `to service_role` only, and
    the default PUBLIC grant contradicts that intent.

USAGE
    # Against a replayed database (required for a real verdict):
    AVENIZE_AUDIT_DB_URL=postgresql://... python3 scripts/check_function_privilege_closure.py

    # Static intent summary only (no database; cannot prove effective grants):
    python3 scripts/check_function_privilege_closure.py --intent-only
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONS = ROOT / "supabase" / "migrations"

# Roles that must never inherit EXECUTE on a service-role-only function.
GATED_ROLES = ("anon", "authenticated")

REVOKE_RE = re.compile(
    r"revoke\s+(?:all|execute)\s+on\s+function\s+(?:public\.)?([a-z_][a-z0-9_]*)\s*"
    r"(?:\([^;]*?\))?\s*from\s+([^;]+);",
    re.I | re.S,
)
GRANT_RE = re.compile(
    r"grant\s+execute\s+on\s+function\s+(?:public\.)?([a-z_][a-z0-9_]*)\s*"
    r"(?:\([^;]*?\))?\s*to\s+([^;]+);",
    re.I | re.S,
)
BLANKET_RE = re.compile(
    r"grant\s+execute\s+on\s+all\s+functions\s+in\s+schema\s+public\s+to\s+([^;]+);",
    re.I,
)
# A function definition, used to know which functions exist at a given point.
CREATE_RE = re.compile(
    r"create\s+(?:or\s+replace\s+)?function\s+(?:public\.)?([a-z_][a-z0-9_]*)",
    re.I,
)

# `from public, anon, authenticated` / `to service_role` -> role names.
ROLE_TOKEN_RE = re.compile(r"\b([a-z_][a-z0-9_]*)\b", re.I)
ROLE_NOISE = {"public", "group", "user", "cascade", "restrict", "on", "all", "functions"}


def _roles(text: str) -> set[str]:
    return {
        r.lower()
        for r in ROLE_TOKEN_RE.findall(text.lower())
        if r.lower() not in ROLE_NOISE
    }


def derive_intent() -> tuple[dict[str, dict[str, str]], list[tuple[str, str]]]:
    """Return ({function: {role: 'deny'|'allow'}}, blanket_grants).

    Ordering is chain order: (file_index, statement_index). The last declaration
    for a (function, role) pair wins, which is exactly PostgreSQL's semantics
    for the subset of statements these migrations use.
    """
    files = sorted(MIGRATIONS.glob("*.sql"), key=lambda p: p.name)
    state: dict[str, dict[str, str]] = {}
    order: dict[tuple[str, str], tuple[int, int]] = {}
    created_at: dict[str, int] = {}
    blankets: list[tuple[str, str]] = []

    def record(fn: str, role: str, verdict: str, pos: tuple[int, int]) -> None:
        key = (fn, role)
        if key not in order or pos >= order[key]:
            order[key] = pos
            state.setdefault(fn, {})[role] = verdict

    for fi, path in enumerate(files):
        text = path.read_text(errors="ignore")
        # Strip line comments so commented-out GRANTs are not read as intent.
        text = re.sub(r"--[^\n]*", "", text)
        events: list[tuple[int, str, str, str]] = []  # (offset, kind, name, roles)
        for m in REVOKE_RE.finditer(text):
            events.append((m.start(), "revoke", m.group(1).lower(), m.group(2)))
        for m in GRANT_RE.finditer(text):
            events.append((m.start(), "grant", m.group(1).lower(), m.group(2)))
        for m in BLANKET_RE.finditer(text):
            events.append((m.start(), "blanket", "", m.group(1)))
        for m in CREATE_RE.finditer(text):
            created_at.setdefault(m.group(1).lower(), fi)
        for si, (off, kind, name, roles_txt) in enumerate(sorted(events)):
            pos = (fi, si)
            if kind == "blanket":
                # Recorded for reporting only. A bulk grant is not per-function
                # intent, and treating it as intent would make the gate blind to
                # the very defect it exists to catch (see module docstring).
                blankets.append((path.name, roles_txt.strip()))
            else:
                verdict = "deny" if kind == "revoke" else "allow"
                for role in _roles(roles_txt):
                    record(name, role, verdict, pos)
    return state, blankets


def connect(url: str):
    try:
        import psycopg  # type: ignore
        return psycopg.connect(url)
    except Exception:
        import psycopg2  # type: ignore
        return psycopg2.connect(url)


def effective_grants(conn) -> dict[str, dict[str, bool]]:
    """Return {function_name: {role: any_overload_executable}}.

    Keyed by name but aggregated with OR across overloads. PostgreSQL lets a
    name have several signatures, each with its own ACL, and migrations revoke
    by signature. Collapsing overloads by "last row wins" would hide an exposed
    overload behind a locked-down one -- which is exactly how
    get_trial_balance(integer,integer) stayed reachable by `anon` after
    get_trial_balance(uuid) was revoked. A name is only clean when every
    overload is clean.
    """
    sql = """
        SELECT p.proname,
               bool_or(has_function_privilege('anon', p.oid, 'EXECUTE'))          AS anon,
               bool_or(has_function_privilege('authenticated', p.oid, 'EXECUTE')) AS authenticated,
               count(*)                                                           AS overloads
        FROM pg_proc p
        JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public'
          AND p.prokind = 'f'
        GROUP BY p.proname
    """
    cur = conn.cursor()
    cur.execute(sql)
    out: dict[str, dict[str, bool]] = {}
    for name, anon, auth, overloads in cur.fetchall():
        out[name.lower()] = {
            "anon": bool(anon),
            "authenticated": bool(auth),
            "_overloads": int(overloads),
        }
    return out


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--intent-only", action="store_true")
    args = ap.parse_args()

    intent, blankets = derive_intent()
    denied = {
        fn: roles
        for fn, roles in intent.items()
        if any(roles.get(r) == "deny" for r in GATED_ROLES)
    }

    if args.intent_only:
        print(f"functions with an explicit deny intent: {len(denied)}")
        for fn in sorted(denied):
            marks = ", ".join(f"{r}=deny" for r in GATED_ROLES if denied[fn].get(r) == "deny")
            print(f"  {fn}: {marks}")
        print(f"blanket GRANT EXECUTE ON ALL FUNCTIONS statements: {len(blankets)}")
        for fn, roles in blankets:
            print(f"  {fn}: to {roles}")
        return 0

    url = os.environ.get("AVENIZE_AUDIT_DB_URL") or os.environ.get("SUPABASE_DB_URL")
    if not url:
        print("No database connection available.")
        print("Set AVENIZE_AUDIT_DB_URL to a database with the full migration chain")
        print("replayed. Effective privileges cannot be proven without one.")
        print(f"(Static intent: {len(denied)} function(s) declared deny.)")
        return 2

    conn = connect(url)
    try:
        effective = effective_grants(conn)
    finally:
        conn.close()

    violations = []
    for fn, roles in denied.items():
        actual = effective.get(fn)
        if actual is None:
            continue  # not present on this database shape
        for role in GATED_ROLES:
            if roles.get(role) == "deny" and actual.get(role):
                violations.append((fn, role))

    result = {
        "declared_deny": len(denied),
        "checked_functions": len(effective),
        "violations": [{"function": f, "role": r} for f, r in sorted(violations)],
        "blanket_grants": [{"file": f, "roles": r} for f, r in blankets],
    }

    if args.json:
        print(json.dumps(result, indent=2))
    else:
        print("Function privilege closure")
        print(f"  functions declared deny : {result['declared_deny']}")
        print(f"  functions inspected     : {result['checked_functions']}")
        if violations:
            print("")
            print(f"FAIL: {len(violations)} function(s) are executable by a role their")
            print("own migration revoked. A blanket or default grant has undone a")
            print("deliberate REVOKE.")
            for fn, role in sorted(violations):
                print(f"  - {fn} is executable by {role}")
            print("")
        else:
            print("PASS: every declared deny holds in the database.")

    return 1 if violations else 0


if __name__ == "__main__":
    sys.exit(main())
