#!/usr/bin/env python3
"""Verify a rehearsal replica carries production's function privileges.

A schema-only ``pg_dump`` omits every GRANT/REVOKE, so a restored replica grants
EXECUTE to PUBLIC on every function. Rehearsing a privilege-sensitive migration
against such a replica is not a rehearsal: migrations that *select* functions by
``has_function_privilege(...)`` see a different set than production does, and can
inject behaviour into internals production never exposes.

This compares, for every ``public`` function, the replica's ``authenticated``
EXECUTE privilege against production's, and reports the divergence. It exits
non-zero when the replica over- or under-grants, or when a caller-supplied
selection predicate returns a different set of signatures on the replica than on
production.

Usage::

    python3 scripts/verify_replica_privilege_parity.py \
        --production "$SUPABASE_DB_URL" --replica "$REPLICA_DB_URL"

    # additionally assert a specific predicate selects the same functions:
    python3 scripts/verify_replica_privilege_parity.py \
        --production "$SUPABASE_DB_URL" --replica "$REPLICA_DB_URL" \
        --predicate-file supabase/contract/tenant_guard_injection_predicate.sql
"""

from __future__ import annotations

import argparse
import os
import subprocess
import sys

SIGNATURE_SQL = """
SELECT p.proname || '(' || pg_get_function_identity_arguments(p.oid) || ')'
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public' AND p.prokind = 'f'
ORDER BY 1
"""

PRIVILEGE_SQL = """
SELECT p.proname || '(' || pg_get_function_identity_arguments(p.oid) || ')'
       || '|' || has_function_privilege('authenticated', p.oid, 'EXECUTE')::text
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public' AND p.prokind = 'f'
ORDER BY 1
"""


def run_sql(url: str, sql: str) -> list[str]:
    """Run ``sql`` against ``url`` read-only and return non-empty result rows."""
    env = dict(os.environ)
    env["PGOPTIONS"] = "-c default_transaction_read_only=on"
    result = subprocess.run(
        ["psql", url, "-tA", "-v", "ON_ERROR_STOP=1", "-c", sql],
        capture_output=True,
        text=True,
        env=env,
    )
    if result.returncode != 0:
        raise SystemExit(f"query failed against {_redact(url)}:\n{result.stderr.strip()}")
    return [line for line in result.stdout.splitlines() if line.strip()]


def _redact(url: str) -> str:
    """Return ``url`` with any password removed, for safe logging."""
    if "@" not in url:
        return url
    scheme, rest = url.split("://", 1) if "://" in url else ("", url)
    creds, host = rest.rsplit("@", 1)
    user = creds.split(":", 1)[0]
    return f"{scheme}://{user}:***@{host}" if scheme else f"{user}:***@{host}"


def parse_privileges(rows: list[str]) -> dict[str, str]:
    parsed = {}
    for row in rows:
        signature, _, granted = row.rpartition("|")
        parsed[signature] = granted
    return parsed


def compare_privileges(prod: dict[str, str], replica: dict[str, str]) -> tuple[list[str], list[str]]:
    """Return ``(failures, notes)``.

    Only privilege divergence on functions present in both is a failure. A
    pre-apply replica legitimately carries objects production does not yet have
    (the convergence plan's drift set), so object-count differences are notes.
    """
    notes = []
    failures = []
    only_replica = sorted(set(replica) - set(prod))
    if only_replica:
        notes.append(
            f"{len(only_replica)} function(s) exist on the replica but not in production "
            f"(expected pre-apply drift; the reviewed set removes these)"
        )
    over = sorted(s for s in set(prod) & set(replica) if prod[s] == "false" and replica[s] == "true")
    under = sorted(s for s in set(prod) & set(replica) if prod[s] == "true" and replica[s] == "false")
    if over:
        failures.append(
            f"{len(over)} function(s) over-grant authenticated EXECUTE on the replica "
            f"(production denies them); a predicate keyed on this privilege selects too many"
        )
    if under:
        failures.append(
            f"{len(under)} function(s) under-grant authenticated EXECUTE on the replica"
        )
    return failures, notes


def compare_predicate(prod_rows: list[str], replica_rows: list[str], label: str) -> list[str]:
    prod_set, replica_set = set(prod_rows), set(replica_rows)
    if prod_set == replica_set:
        return []
    extra = sorted(replica_set - prod_set)
    missing = sorted(prod_set - replica_set)
    detail = []
    if extra:
        detail.append(f"{len(extra)} extra on replica, e.g. {extra[:3]}")
    if missing:
        detail.append(f"{len(missing)} missing on replica, e.g. {missing[:3]}")
    return [f"predicate {label!r} selects a different set ({'; '.join(detail)})"]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--production", required=True, help="production connection URL (read-only)")
    parser.add_argument("--replica", required=True, help="rehearsal replica connection URL")
    parser.add_argument(
        "--predicate-file",
        action="append",
        default=[],
        help="SQL file returning signatures a migration selects by privilege; "
        "repeatable. Compared between production and replica.",
    )
    args = parser.parse_args()

    print(f"production: {_redact(args.production)}")
    print(f"replica:    {_redact(args.replica)}")

    prod_priv = parse_privileges(run_sql(args.production, PRIVILEGE_SQL))
    replica_priv = parse_privileges(run_sql(args.replica, PRIVILEGE_SQL))
    print(f"functions: production={len(prod_priv)} replica={len(replica_priv)}")

    failures, notes = compare_privileges(prod_priv, replica_priv)

    for path in args.predicate_file:
        with open(path, encoding="utf-8") as handle:
            predicate = handle.read()
        failures += compare_predicate(
            run_sql(args.production, predicate),
            run_sql(args.replica, predicate),
            os.path.basename(path),
        )

    for note in notes:
        print(f"note: {note}")

    if failures:
        print("\nFAIL: replica is not privilege-equivalent to production")
        for failure in failures:
            print(f"  - {failure}")
        print(
            "\nRebuild the replica with production's ACL layer. A schema-only dump drops\n"
            "every GRANT/REVOKE; use `pg_dump -Fc` and `pg_restore` (which carry ACLs), or\n"
            "generate GRANT/REVOKE statements from pg_proc.proacl and apply them."
        )
        return 1

    print("\nOK: replica is privilege-equivalent to production")
    return 0


if __name__ == "__main__":
    sys.exit(main())
