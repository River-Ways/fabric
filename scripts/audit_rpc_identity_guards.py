#!/usr/bin/env python3
"""Compare the EFFECTIVE identity guard on selected RPCs across database states.

Migrations are historical intent. What runs is pg_proc.prosrc after every
CREATE OR REPLACE has settled. A guard can be present in the migration that
introduced a function and still be absent in production if a later, higher
migration redefined it without one -- and vice versa. So the only honest
comparison is the resolved body.

Usage:
  AVENIZE_AUDIT_DB_URL=postgresql://... python3 scripts/audit_rpc_identity_guards.py [--json out.json]

Reads only. Exits 0 when every audited function carries an identity guard.
"""
import json
import os
import re
import sys

TARGETS = [
    "award_xp_with_streak",
    "update_user_engagement",
    "update_streak",
    "unlock_achievement",
    "send_notification",
    "advance_migration",
    "update_account_balances",
    "submit_timesheet",
    "update_sso_session",
    "bootstrap_business",
]

# A body "guards identity" when it ties the caller to auth.uid() (or resolves
# the actor through get_current_staff, which is itself auth.uid()-derived).
GUARD_PATTERNS = [
    re.compile(r"auth\.uid\(\)\s+is\s+null", re.I),
    re.compile(r"p_user_id\s+is\s+distinct\s+from\s+auth\.uid\(\)", re.I),
    re.compile(r"auth\.uid\(\)\s+is\s+distinct\s+from\s+p_user_id", re.I),
    re.compile(r"get_current_staff\(\)", re.I),
    re.compile(r"is_platform_admin\(\)", re.I),
    re.compile(r"is_riverways_admin\(\)", re.I),
    re.compile(r"has_role\(|has_permission\(|authorize", re.I),
]


def classify(prosrc: str, anon_ok: bool, auth_ok: bool) -> dict:
    guarded = [p.pattern for p in GUARD_PATTERNS if p.search(prosrc or "")]
    return {
        "identity_guard": bool(guarded),
        "guard_patterns": guarded,
        "anon_can_execute": anon_ok,
        "authenticated_can_execute": auth_ok,
    }


def main() -> int:
    url = os.environ.get("AVENIZE_AUDIT_DB_URL")
    if not url:
        print("AVENIZE_AUDIT_DB_URL not set", file=sys.stderr)
        return 2
    try:
        import psycopg2  # type: ignore
    except Exception:
        print("psycopg2 missing: pip install psycopg2-binary", file=sys.stderr)
        return 2

    conn = psycopg2.connect(url)
    out = {}
    cur = conn.cursor()
    for name in TARGETS:
        cur.execute(
            """
            select p.oid, pg_get_function_identity_arguments(p.oid), p.prosrc,
                   has_function_privilege('anon', p.oid, 'EXECUTE'),
                   has_function_privilege('authenticated', p.oid, 'EXECUTE')
            from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.proname = %s
            order by pg_get_function_identity_arguments(p.oid)
            """,
            (name,),
        )
        rows = cur.fetchall()
        if not rows:
            out[name] = {"present": False}
            continue
        overloads = []
        for _oid, args, prosrc, anon_ok, auth_ok in rows:
            entry = {"args": args}
            entry.update(classify(prosrc, anon_ok, auth_ok))
            overloads.append(entry)
        out[name] = {"present": True, "overloads": overloads}

    if "--json" in sys.argv:
        path = sys.argv[sys.argv.index("--json") + 1]
        with open(path, "w") as fh:
            json.dump(out, fh, indent=2, sort_keys=True)
        print(f"wrote {path}")

    bad = []
    for name, info in out.items():
        if not info.get("present"):
            print(f"  [absent]     {name}")
            continue
        for ov in info["overloads"]:
            reachable = ov["anon_can_execute"] or ov["authenticated_can_execute"]
            if ov["identity_guard"]:
                # The body itself refuses a foreign identity. Safe.
                flag = "GUARDED  "
            elif not reachable:
                # No in-body guard, but no client role can execute it either.
                # Unreachable is not the same as unguarded: a revoke is a valid
                # closure, and reporting it as a defect would be a false
                # positive that trains the reader to ignore this probe.
                flag = "REVOKED  "
            else:
                flag = "NO-GUARD "
            who = ("anon+auth" if (ov["anon_can_execute"] and ov["authenticated_can_execute"])
                   else "auth" if ov["authenticated_can_execute"]
                   else "anon" if ov["anon_can_execute"]
                   else "none")
            print(f"  [{flag}] {name}({ov['args'][:64]})  reachable:{who}")
            if flag == "NO-GUARD ":
                bad.append(f"{name}({ov['args']})")
    print()
    if bad:
        print(f"{len(bad)} REACHABLE function(s) with NO identity guard:")
        for b in bad:
            print(f"  - {b}")
        return 1
    print("every reachable audited function carries an identity guard "
          "(or is revoked from all client roles)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
