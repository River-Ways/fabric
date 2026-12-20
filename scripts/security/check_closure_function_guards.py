#!/usr/bin/env python3
"""check_closure_function_guards.py — fail-closed verification of the
resource-ownership security closure (C1).

Why this exists
---------------
Object-level contract verification answers "does this function exist?" and
"does it have the recorded signature?". It CANNOT answer "does this function
still contain its authorization guard?". C1 changes the *bodies* of functions
that already exist, so:

  * a function whose guard was never applied is reported PRESENT (the object
    exists) — the exact reason the drift-driven planner omitted C1;
  * a function whose guard was silently removed by a later migration is also
    reported PRESENT.

Both are cross-tenant BOLA/IDOR exposures that every existing gate misses.

This checker verifies the AUTHORIZATION EVIDENCE inside the function body:

  1. every function the closure defines must be present;
  2. a SECURITY DEFINER function must contain at least one authorization
     marker (it bypasses RLS, so the check must be inside the body);
  3. the membership helper must gate anonymous sessions;
  4. EXECUTE must NOT be granted to `anon`/`PUBLIC`;
  5. no migration that sorts AFTER the closure may re-grant EXECUTE to `anon`
     (a later blanket grant must not be able to restore anonymous execution).

Modes
-----
  (default)      static/source verification of the closure file + grant ordering.
                 No database required — this is the CI gate.
  --live         additionally connect to the database and verify each function's
                 live body, live anon EXECUTE privilege, and presence.
                 Requires SUPABASE_DB_URL or PG* connection env.

Exit 0 only when every check passes. Anything unverifiable exits nonzero — a
check that cannot run is NOT a pass.

Usage:
  python3 scripts/security/check_closure_function_guards.py
  python3 scripts/security/check_closure_function_guards.py --live
  python3 scripts/security/check_closure_function_guards.py --closure <file.sql>
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
MIGRATIONS = ROOT / "supabase" / "migrations"

# The canonical security closure this checker protects.
DEFAULT_CLOSURE = MIGRATIONS / "zzzzzzzzzzzzzzzzzzzzzzzzzzz_redteam_resource_ownership_closure.sql"

# The exact set of functions the closure must define. Pinned so that deleting a
# guarded function from the closure (a silent reduction of the security fix) is a
# hard failure, not a smaller-but-green result.
EXPECTED_CLOSURE_FUNCTIONS = {
    "is_business_member",
    "assert_staff_in_business",
    "get_account_balance",
    "get_direct_reports",
    "get_full_team",
    "objective_progress",
    "acknowledge_recommendation",
    "set_recommendation_decision",
    "mark_recommendation_acted",
    "record_recommendation_outcome",
    "update_leave_balance",
    "deny_time_off",
    "submit_timesheet",
    "recompute_timesheet_totals",
    "increment_saved_search_use",
    "mark_notification_read",
    "award_xp",
    "unlock_achievement",
    "update_streak",
    "increment_user_learning",
}

# Authorization evidence that must appear inside a SECURITY DEFINER body.
GUARD_MARKERS = (
    "assert_business_access",
    "assert_staff_in_business",
    "is_business_member",
    "get_current_accessible_businesses",
    "auth.uid()",
    "request.jwt.claims",
)

# The membership helper must deny anonymous sessions explicitly.
ANON_GATE_MARKERS = ("'anon'", '"anon"', "request.jwt.claims")

# A function body is extracted between the `AS $tag$` opener and its closer.
RE_FUNC = re.compile(
    r"CREATE\s+OR\s+REPLACE\s+FUNCTION\s+(?:public\.)?([a-zA-Z_][a-zA-Z0-9_]*)",
    re.IGNORECASE,
)
RE_DOLLAR_OPEN = re.compile(r"\bAS\s+\$([a-zA-Z_]*)\$", re.IGNORECASE)
RE_SECURITY_DEFINER = re.compile(r"SECURITY\s+DEFINER", re.IGNORECASE)

# A later migration re-granting EXECUTE to anon — either blanket or by name.
RE_BLANKET_ANON_GRANT = re.compile(
    r"GRANT\s+EXECUTE\s+ON\s+ALL\s+FUNCTIONS.*?TO[^;]*\banon\b",
    re.IGNORECASE | re.DOTALL,
)


class Violation(Exception):
    pass


def parse_functions(sql: str) -> list[dict]:
    """Return [{name, header, body, secdef}] for every CREATE OR REPLACE FUNCTION."""
    funcs: list[dict] = []
    for m in RE_FUNC.finditer(sql):
        name = m.group(1)
        # Header = the signature up to the dollar-quoted body opener.
        opener = RE_DOLLAR_OPEN.search(sql, m.end())
        if not opener:
            # No dollar-quoted body (e.g. a one-line LANGUAGE sql function using
            # a single-quoted string). Fall back to the next statement boundary.
            end = sql.find(";", m.end())
            header = sql[m.start():end if end != -1 else len(sql)]
            funcs.append({"name": name, "header": header, "body": header,
                          "secdef": bool(RE_SECURITY_DEFINER.search(header))})
            continue
        tag = opener.group(1)
        closer = re.compile(r"\$" + re.escape(tag) + r"\$")
        close = closer.search(sql, opener.end())
        body = sql[opener.end():close.start()] if close else sql[opener.end():]
        header = sql[m.start():opener.end()]
        funcs.append({
            "name": name,
            "header": header,
            "body": body,
            "secdef": bool(RE_SECURITY_DEFINER.search(header)),
        })
    return funcs


def check_source(closure: Path) -> tuple[list[str], list[dict]]:
    """Static verification of the closure file itself."""
    problems: list[str] = []
    if not closure.exists():
        return [f"closure migration not found: {closure}"], []
    sql = closure.read_text(errors="ignore")
    funcs = parse_functions(sql)
    if not funcs:
        return [f"{closure.name} defines no functions"], []

    # The closure must define exactly the pinned function set. A missing function
    # means a guarded RPC lost its guard; a surprise function means the closure was
    # edited without updating the pin.
    defined = {f["name"] for f in funcs}
    missing = EXPECTED_CLOSURE_FUNCTIONS - defined
    extra = defined - EXPECTED_CLOSURE_FUNCTIONS
    if missing:
        problems.append(
            "closure is missing pinned function(s): " + ", ".join(sorted(missing))
        )
    if extra:
        problems.append(
            "closure defines unexpected function(s) not in the pin: " + ", ".join(sorted(extra))
        )

    for f in funcs:
        has_guard = any(marker in f["body"] for marker in GUARD_MARKERS)
        if f["secdef"] and not has_guard:
            problems.append(
                f"{f['name']} is SECURITY DEFINER but its body has no authorization "
                f"marker (RLS is bypassed, so the guard must be inside the body)"
            )
        if not f["secdef"] and not has_guard:
            problems.append(f"{f['name']} has no authorization marker in its body")
        # Membership helper must gate anonymous sessions.
        if f["name"] == "is_business_member":
            if not any(m in f["body"] for m in ANON_GATE_MARKERS):
                problems.append(
                    "is_business_member does not gate anonymous sessions "
                    "(no request.jwt.claims / 'anon' branch)"
                )

    # Every function the closure declares must be listed in its REVOKE block so
    # the anonymous grant is removed.
    revoke_block = ""
    m = re.search(r"FOR\s+r\s+IN\s+SELECT.*?LOOP", sql, re.IGNORECASE | re.DOTALL)
    if m:
        revoke_block = sql[m.start():]
    for f in funcs:
        if f["name"] == "is_business_member":
            continue  # granted to authenticated by design; anon gated in-body
        if f["name"] not in revoke_block:
            problems.append(
                f"{f['name']} is not named in the closure's REVOKE/GRANT block — "
                "anon EXECUTE may survive"
            )
    return problems, funcs


def check_later_grants(closure: Path, func_names: set[str]) -> list[str]:
    """No migration sorting AFTER the closure may restore anon EXECUTE."""
    problems: list[str] = []
    name = closure.name
    for f in sorted(MIGRATIONS.glob("*.sql")):
        if f.name <= name:
            continue
        text = f.read_text(errors="ignore")
        if RE_BLANKET_ANON_GRANT.search(text):
            problems.append(
                f"{f.name} sorts after the closure and blanket-grants EXECUTE to anon "
                "— it can restore anonymous execution"
            )
        for fn in func_names:
            pat = re.compile(
                rf"GRANT\s+EXECUTE\s+ON\s+FUNCTION\s+(?:public\.)?{re.escape(fn)}\b[^;]*TO[^;]*\banon\b",
                re.IGNORECASE | re.DOTALL,
            )
            if pat.search(text):
                problems.append(
                    f"{f.name} sorts after the closure and grants anon EXECUTE on {fn}"
                )
    return problems


def check_live(func_names: set[str]) -> list[str]:
    """Connect to the database and verify live bodies + privileges."""
    try:
        import psycopg  # type: ignore
    except Exception:  # noqa: BLE001
        return ["psycopg is not installed — live verification cannot run (BLOCKED, not PASS)"]
    dsn = os.environ.get("SUPABASE_DB_URL") or os.environ.get("DATABASE_URL")
    if not dsn:
        return ["SUPABASE_DB_URL/DATABASE_URL not set — live verification cannot run (BLOCKED)"]
    problems: list[str] = []
    try:
        conn = psycopg.connect(dsn, connect_timeout=30)
    except Exception as e:  # noqa: BLE001
        return [f"cannot connect for live verification: {e} (BLOCKED)"]
    try:
        conn.read_only = True
        with conn.cursor() as cur:
            cur.execute("BEGIN READ ONLY")
            for fn in sorted(func_names):
                cur.execute(
                    """select p.oid, p.prosecdef, pg_get_functiondef(p.oid)
                       from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public' and p.proname = %s""",
                    (fn,),
                )
                rows = cur.fetchall()
                if not rows:
                    problems.append(f"LIVE: {fn} is ABSENT (closure not applied)")
                    continue
                for oid, secdef, ddl in rows:
                    cur.execute(
                        "select has_function_privilege('anon', %s::oid, 'EXECUTE')",
                        (oid,),
                    )
                    anon = cur.fetchone()[0]
                    if anon:
                        problems.append(f"LIVE: {fn} is executable by anon")
                    if secdef and not any(m in ddl for m in GUARD_MARKERS):
                        problems.append(
                            f"LIVE: {fn} is SECURITY DEFINER with no authorization "
                            "marker in its body (cross-tenant exposure)"
                        )
            cur.execute("ROLLBACK")
    finally:
        conn.close()
    return problems


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--closure", default=str(DEFAULT_CLOSURE))
    ap.add_argument("--live", action="store_true",
                    help="also verify the live database bodies and privileges")
    ap.add_argument("--json", dest="json_out", default=None)
    args = ap.parse_args()

    closure = Path(args.closure)
    problems, funcs = check_source(closure)
    func_names = {f["name"] for f in funcs}
    if funcs:
        problems += check_later_grants(closure, func_names)
    if args.live:
        problems += check_live(func_names)

    try:
        closure_label = str(closure.resolve().relative_to(ROOT))
    except ValueError:
        closure_label = str(closure)

    report = {
        "closure": closure_label,
        "functions": sorted(func_names),
        "function_count": len(func_names),
        "live_checked": bool(args.live),
        "violations": problems,
        "verdict": "PASS" if not problems else "FAIL",
    }
    if args.json_out:
        Path(args.json_out).write_text(json.dumps(report, indent=2) + "\n")

    print("Closure function-guard verification")
    print("─" * 36)
    print(f"closure        : {report['closure']}")
    print(f"functions      : {report['function_count']}")
    print(f"live verified  : {report['live_checked']}")
    if problems:
        print(f"\nVIOLATIONS ({len(problems)}):")
        for p in problems:
            print(f"  - {p}")
        print("\nRESULT: FAIL — the security closure is not fully in force.")
        return 1
    print("\nRESULT: PASS — every closure function carries its authorization guard"
          + (" (live verified)." if args.live else " (source verified)."))
    return 0


if __name__ == "__main__":
    sys.exit(main())
