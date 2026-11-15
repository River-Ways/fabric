#!/usr/bin/env python3
"""Migration-location guard.

A migration that lives outside ``supabase/migrations/`` is never applied. Every
migration tool in this repo globs that one directory:

  * ``scripts/check_migration_apply.py``  (the CI apply gate)
  * ``scripts/apply_migrations_live.sh``
  * ``scripts/plan_migration_convergence.py``

so a ``*.sql`` migration committed anywhere else is dead code: it reads as a
control in review but no runner ever executes it. That is exactly how commit
``ac47415d`` shipped a SECURITY DEFINER authorization repair
(``zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_approval_business_scope.sql``) at the
repository root, invisible to CI, the convergence planner and the contract
manifest.

This guard fails closed: it exits nonzero when a migration-shaped ``*.sql`` file
exists outside the allowed directories. It is a location check only - it never
reads a database, never touches the network, and never rewrites a file.

Allowed directories (a ``*.sql`` here is a test fixture or a migration):
  * ``supabase/migrations``  - the canonical migration chain
  * ``supabase/tests``       - database test fixtures
  * ``tests/database``       - database test fixtures

A stray file that predates this guard and is awaiting a human placement decision
is listed in ``scripts/migration_location_baseline.json`` (same convention as
``scripts/migration_apply_baseline.json``). A baselined stray is reported loudly
but does not fail the gate; any NEW stray fails closed, and a baseline entry that
no longer matches a real stray also fails so the baseline cannot rot.

Usage:
  python3 scripts/check_migration_locations.py [--root DIR] [--baseline FILE]

Exit codes:
  0  no NEW stray ``*.sql`` file outside an allowed directory
  1  a NEW stray exists, or the baseline is stale/malformed
"""

from __future__ import annotations

import argparse
import json
import os
import sys

ALLOWED_DIRS = (
    os.path.join("supabase", "migrations"),
    os.path.join("supabase", "tests"),
    os.path.join("tests", "database"),
)

DEFAULT_BASELINE = os.path.join("scripts", "migration_location_baseline.json")

# Directories that never contain repository migrations: dependency trees and
# generated output. Skipped so the scan stays cheap and deterministic.
SKIP_DIR_NAMES = {".git", "node_modules", "dist", "build", "coverage", ".venv", "__pycache__"}

# The one pre-existing stray was explicitly reviewed as a temporary exception.
# Pin the exception in code: editing the JSON baseline alone must not whitelist
# another migration or silently replace the reviewed path.
REVIEWED_BASELINE_STRAYS = (
    "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_approval_business_scope.sql",
)


def find_stray_sql(root: str) -> list[str]:
    """Return repo-relative paths of ``*.sql`` files outside ALLOWED_DIRS."""
    allowed = {os.path.normpath(os.path.join(root, d)) for d in ALLOWED_DIRS}
    stray: list[str] = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in SKIP_DIR_NAMES]
        here = os.path.normpath(dirpath)
        if any(here == a or here.startswith(a + os.sep) for a in allowed):
            continue
        for name in filenames:
            if name.endswith(".sql"):
                stray.append(os.path.relpath(os.path.join(here, name), root))
    return sorted(stray)


class BaselineError(Exception):
    """Raised when the baseline exists but cannot be trusted."""


def load_baseline(path: str) -> list[str] | None:
    """Return the baselined stray paths, or None when there is no baseline file.

    A present-but-malformed baseline raises ``BaselineError`` so the gate fails
    closed: an unreadable baseline must never be read as "nothing is known".
    """
    if not os.path.exists(path):
        return None
    try:
        with open(path, encoding="utf-8") as fh:
            data = json.load(fh)
    except (OSError, json.JSONDecodeError) as exc:
        raise BaselineError(f"baseline {path} is not valid JSON: {exc}") from exc
    entries = data.get("known_stray_migrations") if isinstance(data, dict) else None
    if not isinstance(entries, list) or any(not isinstance(x, str) for x in entries):
        raise BaselineError(f"baseline {path} must have a `known_stray_migrations` list of strings.")
    if entries != list(REVIEWED_BASELINE_STRAYS):
        raise BaselineError(
            "baseline entries do not match the code-reviewed allowlist; "
            "adding, replacing, or duplicating a baselined migration requires "
            "a reviewed change to this checker"
        )
    return entries


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Fail closed on migrations outside supabase/migrations/.")
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    parser.add_argument("--root", default=root, help="repository root to scan")
    parser.add_argument(
        "--baseline",
        default=os.path.join(root, DEFAULT_BASELINE),
        help="baseline of known stray migrations awaiting a human decision",
    )
    args = parser.parse_args(argv)

    stray = find_stray_sql(os.path.abspath(args.root))
    try:
        baseline = load_baseline(args.baseline)
    except BaselineError as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        return 1

    if baseline is None:
        # No baseline: every stray is new, so the guard is strict.
        baseline = []

    new_stray = [p for p in stray if p not in baseline]
    stale_baseline = [p for p in baseline if p not in stray]

    if stray:
        print("NOTE: known stray *.sql file(s) outside an allowed directory:", file=sys.stderr)
        for path in stray:
            tag = "baselined" if path in baseline else "NEW"
            print(f"  - [{tag}] {path}", file=sys.stderr)

    if stale_baseline:
        print(
            "FAIL: baseline lists stray migration(s) that no longer exist; remove them:",
            file=sys.stderr,
        )
        for path in stale_baseline:
            print(f"  - {path}", file=sys.stderr)
        return 1

    if new_stray:
        print("FAIL: NEW *.sql file(s) outside an allowed migration directory:", file=sys.stderr)
        for path in new_stray:
            print(f"  - {path}", file=sys.stderr)
        print(
            "\nA migration outside supabase/migrations/ is never applied by any tool "
            "(check_migration_apply.py, apply_migrations_live.sh, plan_migration_convergence.py). "
            "Move it into supabase/migrations/ with the intended dependency order, or remove it "
            "if it is not a migration. Do not silence this check.",
            file=sys.stderr,
        )
        return 1

    if stray:
        print(
            "OK (with baseline): no NEW stray migrations. "
            "Known strays remain and must be resolved by a human placement decision.",
            file=sys.stderr,
        )
    else:
        print("OK: every *.sql file is inside an allowed migration directory.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
