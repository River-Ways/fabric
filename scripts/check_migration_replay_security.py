#!/usr/bin/env python3
"""Replay the migration chain in a separate disposable database and assert security.

This deliberately does not replay over the normal CI database: doing so would
manufacture duplicate-object errors and would not model a fresh migration replay.
Any first-apply or second-apply migration failure, grant-surface drift, or failed post-replay regression makes the gate fail closed.
"""
from __future__ import annotations

import os
import secrets
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MIGRATIONS = ROOT / "supabase" / "migrations"
SHIM = ROOT / "tests" / "database" / "ci_shim.sql"
REGRESSIONS = [
    ROOT / "tests" / "database" / "51_intelligence_capacity_replay_guard.sql",
    ROOT / "tests" / "database" / "49_user_xp_replay_lockdown.sql",
    ROOT / "tests" / "database" / "50_automation_service_role_grants.sql",
    ROOT / "tests" / "database" / "52_payroll_authorization_closure.sql",
    ROOT / "tests" / "database" / "53_finance_authorization_closure.sql",
    ROOT / "tests" / "database" / "57_private_hr_data_lockdown.sql",
    ROOT / "tests" / "database" / "17_money_table_write_lockdown.sql",
    ROOT / "tests" / "database" / "45_user_xp_replay_lockdown.sql",
    ROOT / "tests" / "database" / "49_user_xp_replay_lockdown.sql",
    ROOT / "tests" / "database" / "51_ads_gate_roleless_invite_boundary.sql",
    ROOT / "tests" / "database" / "51_intelligence_capacity_replay_guard.sql",
    ROOT / "tests" / "database" / "52_notification_preferences_channel_repair.sql",
    ROOT / "tests" / "database" / "53_inventory_categories_convergence_repair.sql",
    ROOT / "tests" / "database" / "54_internal_rpc_execute_grants.sql",
    ROOT / "tests" / "database" / "55_deny_all_table_privilege_closure.sql",
    ROOT / "tests" / "database" / "63_sarah_quota_limit_boundary.sql",
    ROOT / "tests" / "database" / "64_seed_ai_roles_tenant_admin_guard.sql",
]

PRIVILEGE_SNAPSHOT_SQL = r"""
SELECT object_kind, grantee_name, object_identity, privilege_type, is_grantable
FROM (
  SELECT
    CASE WHEN c.relkind = 'S' THEN 'sequence' ELSE 'relation' END AS object_kind,
    COALESCE(grantee.rolname, 'PUBLIC') AS grantee_name,
    format('%I.%I', n.nspname, c.relname) AS object_identity,
    acl.privilege_type,
    acl.is_grantable
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  CROSS JOIN LATERAL aclexplode(
    COALESCE(c.relacl, acldefault(CASE WHEN c.relkind = 'S' THEN 'S'::"char" ELSE 'r'::"char" END, c.relowner))
  ) AS acl
  LEFT JOIN pg_roles grantee ON grantee.oid = acl.grantee
  WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p', 'v', 'm', 'f', 'S')
    AND COALESCE(grantee.rolname, 'PUBLIC') IN ('PUBLIC', 'anon', 'authenticated', 'service_role')

  UNION ALL

  SELECT
    'routine' AS object_kind,
    COALESCE(grantee.rolname, 'PUBLIC') AS grantee_name,
    p.oid::regprocedure::text AS object_identity,
    acl.privilege_type,
    acl.is_grantable
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) AS acl
  LEFT JOIN pg_roles grantee ON grantee.oid = acl.grantee
  WHERE n.nspname = 'public'
    AND COALESCE(grantee.rolname, 'PUBLIC') IN ('PUBLIC', 'anon', 'authenticated', 'service_role')
) AS privileges
ORDER BY 1, 2, 3, 4, 5;
"""


def privilege_snapshot(env: dict[str, str]) -> list[str]:
    result = run(
        ["psql", "-X", "-A", "-t", "-F", "\t", "-c", PRIVILEGE_SNAPSHOT_SQL],
        env=env,
        capture=True,
    )
    if result.returncode:
        raise RuntimeError(f"could not capture privilege snapshot: {(result.stderr or result.stdout).strip()}")
    return sorted(line for line in result.stdout.splitlines() if line.strip())


def report_privilege_drift(before: list[str], after: list[str]) -> bool:
    before_set, after_set = set(before), set(after)
    removed, added = sorted(before_set - after_set), sorted(after_set - before_set)
    if not removed and not added:
        print(f"Privilege surface: stable ({len(before_set)} grants across tables, sequences, and routines).")
        return False
    print("FAIL: privilege surface changed between first apply and second apply.", file=sys.stderr)
    for grant in removed:
        print(f"  GRANT-REMOVED {grant}", file=sys.stderr)
    for grant in added:
        print(f"  GRANT-ADDED {grant}", file=sys.stderr)
    return True


def run(command: list[str], *, env: dict[str, str], capture: bool = False) -> subprocess.CompletedProcess[str]:
    return subprocess.run(command, env=env, capture_output=capture, text=True)


def main() -> int:
    if os.environ.get("AVENIZE_ALLOW_DISPOSABLE_REPLAY") != "1":
        print("BLOCKED: set AVENIZE_ALLOW_DISPOSABLE_REPLAY=1 only for a disposable database", file=sys.stderr)
        return 2

    base_database = os.environ.get("PGDATABASE", "")
    if not os.environ.get("PGHOST") or not (
        base_database.startswith("test_") or base_database.startswith("avenize_ci_")
    ):
        print(
            "BLOCKED: require PGHOST and a PGDATABASE beginning with test_ or avenize_ci_; "
            "the replay creates and drops a separate derived database",
            file=sys.stderr,
        )
        return 2

    files = sorted(MIGRATIONS.glob("*.sql"))
    if not files:
        print("FAIL: no migration files found", file=sys.stderr)
        return 1
    if not SHIM.is_file() or any(not path.is_file() for path in REGRESSIONS):
        print("FAIL: required CI shim or replay regression SQL is missing", file=sys.stderr)
        return 1

    # Never delete a predictable/pre-existing database. A fresh random name
    # makes this run the sole owner of the database it creates and later drops.
    replay_database = f"{base_database[:38]}_replay_{secrets.token_hex(4)}"
    admin_env = os.environ.copy()
    replay_env = os.environ.copy()
    replay_env["PGDATABASE"] = replay_database
    created = False

    try:
        created_result = run(
            ["createdb", "--maintenance-db", base_database, replay_database],
            env=admin_env,
            capture=True,
        )
        if created_result.returncode:
            print(
                f"FAIL: could not create unique disposable replay database: "
                f"{created_result.stderr.strip()}",
                file=sys.stderr,
            )
            return 1
        created = True

        shim = run(
            ["psql", "-v", "ON_ERROR_STOP=1", "-q", "-f", str(SHIM)],
            env=replay_env,
            capture=True,
        )
        if shim.returncode:
            print(f"FAIL: CI compatibility shim failed: {(shim.stderr or shim.stdout).strip()}", file=sys.stderr)
            return 1

        def apply_pass(pass_name: str) -> list[tuple[str, str]]:
            pass_failures: list[tuple[str, str]] = []
            for migration_path in files:
                result = run(
                    ["psql", "-v", "ON_ERROR_STOP=1", "-q", "-f", str(migration_path)],
                    env=replay_env,
                    capture=True,
                )
                if result.returncode:
                    output = (result.stderr or result.stdout or "").strip()
                    first_error = next(
                        (line.strip() for line in output.splitlines() if "ERROR:" in line),
                        output.splitlines()[0] if output.splitlines() else "unknown error",
                    )
                    pass_failures.append((migration_path.name, first_error))
            print(
                f"{pass_name}: attempted {len(files)} migrations; "
                f"{len(pass_failures)} execution failure(s)."
            )
            for name, error in pass_failures:
                print(f"  {pass_name.upper()}-ERROR {name}: {error}")
            return pass_failures

        first_apply_failures = apply_pass("First apply")
        try:
            grants_before = privilege_snapshot(replay_env)
        except RuntimeError as error:
            print(f"FAIL: {error}", file=sys.stderr)
            return 1

        # The second pass runs against the exact same database, in the same
        # filename order. This is the idempotency acceptance test; a fresh
        # database created for a separate single pass is not a replay test.
        replay_failures = apply_pass("Second apply (idempotency replay)")
        try:
            grants_after = privilege_snapshot(replay_env)
        except RuntimeError as error:
            print(f"FAIL: {error}", file=sys.stderr)
            return 1
        grant_drift = report_privilege_drift(grants_before, grants_after)

        for regression_path in REGRESSIONS:
            regression = run(
                ["psql", "-v", "ON_ERROR_STOP=1", "-q", "-f", str(regression_path)],
                env=replay_env,
                capture=True,
            )
            if regression.returncode:
                print(f"FAIL: post-replay security regression did not pass: {regression_path.name}", file=sys.stderr)
                print((regression.stderr or regression.stdout or "unknown SQL regression failure").strip(), file=sys.stderr)
                return 1

        if first_apply_failures or replay_failures or grant_drift:
            print(
                "FAIL: migration chain is not certified: "
                f"{len(first_apply_failures)} first-apply failure(s), "
                f"{len(replay_failures)} second-apply replay failure(s), "
                f"grant_surface_drift={grant_drift}; "
                "post-replay regression assertions passed, but this is not an Ads Gate replay PASS.",
                file=sys.stderr,
            )
            return 1

        print("PASS: fresh migration replay completed with zero execution failures and all post-replay security regressions passed.")
        return 0
    finally:
        if created:
            removed = run(
                ["dropdb", "--if-exists", "--maintenance-db", base_database, replay_database],
                env=admin_env,
                capture=True,
            )
            if removed.returncode:
                print(f"WARNING: disposable replay database cleanup failed: {removed.stderr.strip()}", file=sys.stderr)


if __name__ == "__main__":
    raise SystemExit(main())
