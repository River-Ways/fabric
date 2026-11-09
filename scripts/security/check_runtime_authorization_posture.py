#!/usr/bin/env python3
"""
Runtime authorization posture gate.

The runtime triage found that a SECURITY DEFINER function can be reachable by
`anon`/`authenticated` through a PUBLIC-inherited EXECUTE grant while carrying no
tenant guard. Static review does not catch that: it needs the effective
privilege (has_function_privilege folds in PUBLIC) read from a migrated database.

This gate enumerates every SECURITY DEFINER function in `public` that a client
role can execute and that does not reference a recognized authorization marker,
then compares the result against a reviewed allowlist. A NEW unguarded,
client-executable function fails the gate.

The allowlist is deliberately explicit: every entry is either an intentional
public endpoint (token/slug/secret-gated: quote/signature/portal by token, SSO
by slug, exchange rates, API-key verification) or a no-argument catalogue
helper that returns only constants or schema metadata. Anything else belongs
behind a guard or a revoke in the runtime closure migration.

Usage:
  python3 scripts/security/check_runtime_authorization_posture.py \
      [--database-url "$DATABASE_URL"] [--allowlist scripts/security/runtime_authorization_allowlist.json]

Connection is taken from --database-url or the standard PG* environment
variables (PGHOST/PGPORT/PGUSER/PGPASSWORD/PGDATABASE). Requires the `psql`
client on PATH. Exit 0 = posture within the reviewed baseline, 3 = drift.
"""
from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_ALLOWLIST = os.path.join(HERE, "runtime_authorization_allowlist.json")

# Recognized authorization markers. A function whose body references any of
# these is considered guarded. Kept in sync with the runtime triage harness and
# the closure migration's guard helpers.
GUARD_MARKERS = (
    r"auth\.uid",
    r"get_current_staff",
    r"assert_business_access",
    r"assert_staff_in_business",
    r"is_business_member",
    r"is_platform_admin",
    r"is_riverways_admin",
    r"_governance_guard",
    r"can_access_",
    r"can_react_to",
    r"request\.jwt\.claims",
    r"has_permission",
    r"is_org_member",
    r"is_group_",
    r"resolve_current_user_context",
)

QUERY = f"""
WITH trigger_fns AS (SELECT DISTINCT tgfoid FROM pg_trigger)
SELECT p.proname
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.prosecdef
  AND p.oid NOT IN (SELECT tgfoid FROM trigger_fns)
  AND (has_function_privilege('anon', p.oid, 'EXECUTE')
       OR has_function_privilege('authenticated', p.oid, 'EXECUTE'))
  AND coalesce(p.prosrc, '') !~* '({"|".join(GUARD_MARKERS)})'
ORDER BY p.proname;
"""


def psql_args(database_url: str | None) -> list[str]:
    if database_url:
        return ["psql", database_url, "-tA", "-v", "ON_ERROR_STOP=1"]
    return ["psql", "-tA", "-v", "ON_ERROR_STOP=1"]


def run_query(database_url: str | None) -> list[str]:
    proc = subprocess.run(
        psql_args(database_url) + ["-c", QUERY],
        capture_output=True, text=True,
    )
    if proc.returncode != 0:
        print("ERROR: psql query failed:", proc.stderr.strip(), file=sys.stderr)
        sys.exit(2)
    return sorted({ln.strip() for ln in proc.stdout.splitlines() if ln.strip()})


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--database-url", default=os.environ.get("DATABASE_URL"))
    ap.add_argument("--allowlist", default=DEFAULT_ALLOWLIST)
    args = ap.parse_args()

    with open(args.allowlist) as fh:
        baseline = json.load(fh)
    allowed = set(baseline["allow"])
    reviewed_total = baseline.get("reviewed_total")

    live = run_query(args.database_url)
    new = [fn for fn in live if fn not in allowed]
    stale = [fn for fn in allowed if fn not in live]

    print("Runtime authorization posture")
    print("-" * 60)
    print(f"unguarded client-executable : {len(live)}")
    print(f"allowlisted (reviewed)      : {len(allowed)}")
    if reviewed_total is not None:
        print(f"reviewed at                 : {reviewed_total}")

    if stale:
        print("\nNOTE: allowlisted functions no longer present (safe to prune):")
        for fn in stale:
            print(f"  - {fn}")

    if new:
        print("\nUNGUARDED CLIENT-EXECUTABLE FUNCTIONS NOT IN THE ALLOWLIST:")
        for fn in new:
            print(f"  + {fn}")
        print(
            "\nRESULT: FAIL — a new SECURITY DEFINER function is reachable by "
            "anon/authenticated without an authorization marker.\n"
            "Add a guard (assert_business_access / auth.uid check) or a REVOKE "
            "to the runtime closure migration, or add the function to the "
            "allowlist with a justification if it is an intentional public "
            "endpoint.",
            file=sys.stderr,
        )
        return 3

    print("\nRESULT: PASS — no new unguarded client-executable function.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
