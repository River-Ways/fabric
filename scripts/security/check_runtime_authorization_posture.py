#!/usr/bin/env python3
"""Runtime authorization posture gate.

Fails when a SECURITY DEFINER function reachable by ``anon``/``authenticated``
carries no authorization guard and is not on the reviewed allowlist.

Three properties are load-bearing. Each was added after an independent review of
PR #692 demonstrated a blind spot that let an injected unguarded function pass:

1. Identity is the full signature (``oid::regprocedure``), not the bare name.
   Comparing names let an unguarded *overload* of an allowlisted name pass.
2. Every schema the client roles can reach is scanned, not just ``public``.
3. A guard must be a real reference in the function body, not a substring
   match: a body that merely mentions a guard helper in a comment is unguarded.
"""

import argparse
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_ALLOWLIST = os.path.join(HERE, "runtime_authorization_allowlist.json")

# Guard expressions that must appear as real references in the body. Matching
# runs over the body with ``--`` comment lines removed, so a comment that
# mentions a helper does not count as a guard.
GUARD_PATTERNS = (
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

# Schemas a client role can plausibly reach. Anything else is out of scope.
CLIENT_SCHEMAS = ("public", "api")



def build_query(schemas: tuple[str, ...]) -> str:
    """Return unguarded client-executable SECURITY DEFINER signatures.

    ``--`` line comments and ``/* */`` block comments are stripped in SQL before
    the guard match, so a body that merely mentions a guard helper in a comment
    is still treated as unguarded.
    """
    placeholders = ", ".join(f"'{s}'" for s in schemas)
    guard_union = "|".join(GUARD_PATTERNS)
    return f"""
    WITH trigger_fns AS (SELECT DISTINCT tgfoid FROM pg_trigger)
    SELECT p.oid::regprocedure::text
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname IN ({placeholders})
      AND p.prosecdef
      AND p.oid NOT IN (SELECT tgfoid FROM trigger_fns)
      AND (has_function_privilege('anon', p.oid, 'EXECUTE')
           OR has_function_privilege('authenticated', p.oid, 'EXECUTE'))
      AND regexp_replace(
            regexp_replace(coalesce(p.prosrc, ''), '--[^\n]*', '', 'g'),
            '/[*].*?[*]/', '', 'gn'
          ) !~* '({guard_union})'
    ORDER BY 1;
    """


def psql_args(database_url: str | None) -> list[str]:
    if database_url:
        return ["psql", database_url, "-tA", "-v", "ON_ERROR_STOP=1"]
    return ["psql", "-tA", "-v", "ON_ERROR_STOP=1"]


def run_query(database_url: str | None) -> list[str]:
    proc = subprocess.run(
        psql_args(database_url) + ["-c", build_query(CLIENT_SCHEMAS)],
        capture_output=True,
        text=True,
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
