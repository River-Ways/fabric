#!/usr/bin/env python3
"""Apply every migration and fail only on NEW failures.

Why this exists
---------------
The CI step that applies migrations used to end with a bare `echo`, so it
returned 0 no matter what psql did. A broken migration therefore still reported
success, and real breakage (forward references to objects defined in later
files, columns that never existed) accumulated for many sessions without
anyone noticing.

The fix cannot simply be "fail on any error": several legacy migrations are
known to fail when replayed from scratch, and turning that debt into a red
build would block every unrelated change. This gate borrows the ratchet pattern
already used for the design constitution: known failures are recorded in a
baseline, and the build fails only when a migration that is NOT in the baseline
fails to apply.

That means a newly added migration must apply cleanly, which is exactly the
property that kept breaking. When the legacy set is repaired, rerun with
--write-baseline to ratchet the allowance down; the gate prints when baseline
entries start passing so the list cannot silently rot.
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MIGRATIONS = ROOT / "supabase" / "migrations"
BASELINE = Path(__file__).resolve().parent / "migration_apply_baseline.json"


FRESHNESS_QUERY = """
SELECT CASE WHEN
  EXISTS (
    SELECT 1
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relkind IN ('r', 'p', 'v', 'm', 'S', 'f')
      AND NOT EXISTS (
        SELECT 1 FROM pg_depend d
        WHERE d.classid = 'pg_class'::regclass
          AND d.objid = c.oid AND d.deptype = 'e'
      )
  )
  OR EXISTS (
    SELECT 1
    FROM pg_type t
    JOIN pg_namespace n ON n.oid = t.typnamespace
    WHERE n.nspname = 'public'
      AND t.typtype IN ('b', 'c', 'd', 'e', 'r', 'm')
      -- Ignore automatically generated array types, but catch user-defined base
      -- and standalone composite types.
      AND (t.typelem = 0 OR t.typtype <> 'b')
      AND NOT EXISTS (
        SELECT 1 FROM pg_depend d
        WHERE d.classid = 'pg_type'::regclass
          AND d.objid = t.oid AND d.deptype = 'e'
      )
  )
  OR EXISTS (
    SELECT 1
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      -- Exclude only the exact zero-argument CI shim, not arbitrary overloads
      -- that happen to share its name.
      AND p.oid IS DISTINCT FROM to_regprocedure('public.update_updated_at_column()')
      AND NOT EXISTS (
        SELECT 1 FROM pg_depend d
        WHERE d.classid = 'pg_proc'::regclass
          AND d.objid = p.oid AND d.deptype = 'e'
      )
  )
  OR EXISTS (
    SELECT 1
    FROM pg_collation c
    JOIN pg_namespace n ON n.oid = c.collnamespace
    WHERE n.nspname = 'public'
      AND NOT EXISTS (
        SELECT 1 FROM pg_depend d
        WHERE d.classid = 'pg_collation'::regclass
          AND d.objid = c.oid AND d.deptype = 'e'
      )
  )
  OR EXISTS (
    SELECT 1
    FROM pg_operator o
    JOIN pg_namespace n ON n.oid = o.oprnamespace
    WHERE n.nspname = 'public'
      AND NOT EXISTS (
        SELECT 1 FROM pg_depend d
        WHERE d.classid = 'pg_operator'::regclass
          AND d.objid = o.oid AND d.deptype = 'e'
      )
  )
THEN 1 ELSE 0 END
"""


def apply_migrations(replay_names: set[str]) -> tuple[dict[str, str], dict[str, str]]:
    """Apply migrations in order and replay selected files immediately in-place.

    Replays happen directly after the first successful application, before later
    migrations can replace or harden the same objects. This preserves migration
    ordering semantics while testing idempotence.
    """
    failures: dict[str, str] = {}
    replay_failures: dict[str, str] = {}
    files = sorted(MIGRATIONS.glob("*.sql"))

    def apply(path: Path) -> tuple[int, str]:
        result = subprocess.run(
            ["psql", "-v", "ON_ERROR_STOP=1", "-q", "-f", str(path)],
            capture_output=True,
            text=True,
        )
        output = (result.stderr or "") + (result.stdout or "")
        first = next(
            (line.strip() for line in output.splitlines() if "ERROR" in line),
            "unknown error",
        )
        return result.returncode, first

    for path in files:
        code, error = apply(path)
        if code != 0:
            failures[path.name] = error
            if path.name in replay_names:
                replay_failures[path.name] = (
                    "first application failed; replay was not attempted: " + error
                )
            continue
        if path.name in replay_names:
            print(f"REPLAY: {path.name}")
            replay_code, replay_error = apply(path)
            if replay_code != 0:
                replay_failures[path.name] = replay_error
                print(f"REPLAY FAIL: {path.name}: {replay_error}")
            else:
                print(f"REPLAY PASS: {path.name}")

    return failures, replay_failures


def load_baseline() -> list[str]:
    if not BASELINE.exists():
        return []
    data = json.loads(BASELINE.read_text())
    return sorted(data.get("known_failures", []))


def write_baseline(names: list[str]) -> None:
    BASELINE.write_text(
        json.dumps(
            {
                "description": (
                    "Legacy migrations that do not apply cleanly from scratch. "
                    "The CI migration gate fails on any failure NOT listed here. "
                    "Remove entries as they are repaired (the gate reports them)."
                ),
                "known_failures": sorted(names),
            },
            indent=2,
        )
        + "\n"
    )


def assert_fresh_database() -> None:
    """Refuse to run against a database containing pre-existing app objects.

    Checking only two sentinel tables misses partial/foreign schemas that have
    created another relation, type, collation, operator, or routine. Inspect
    public application objects and exclude only extension-owned objects plus
    the exact zero-argument helper installed by the CI shim.
    """
    result = subprocess.run(
        ["psql", "-tAc", FRESHNESS_QUERY],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        print("Could not inspect the database connection.")
        print((result.stderr or "").strip())
        raise SystemExit(1)
    if result.stdout.strip() != "0":
        print(
            "Refusing to run: this database already contains application objects "
            "in the public schema.\n"
            "Migration checks must start from a pristine database; applying the "
            "whole chain here could mask partial-apply or schema-drift failures."
        )
        raise SystemExit(1)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--write-baseline",
        action="store_true",
        help="Record the current first-apply failures as the accepted baseline.",
    )
    parser.add_argument(
        "--check-only",
        action="store_true",
        help="Validate database freshness without applying migrations.",
    )
    parser.add_argument(
        "--replay-migration",
        action="append",
        default=[],
        metavar="FILENAME",
        help="Re-apply this migration immediately after its first successful application; may be repeated.",
    )
    args = parser.parse_args()

    if not MIGRATIONS.is_dir():
        print(f"No migrations directory at {MIGRATIONS}")
        return 1

    available_migrations = {path.name for path in MIGRATIONS.glob("*.sql")}
    missing_replays = sorted(set(args.replay_migration) - available_migrations)
    if missing_replays:
        print("FAIL: requested replay migration(s) do not exist:")
        for name in missing_replays:
            print(f"  - {name}")
        return 1

    assert_fresh_database()
    if args.check_only:
        print("PASS: target database has no pre-existing application objects.")
        return 0

    total = len(sorted(MIGRATIONS.glob("*.sql")))
    failures, replay_failures = apply_migrations(set(args.replay_migration))
    print(f"Applied {total - len(failures)}/{total} migrations cleanly.")

    if args.write_baseline:
        write_baseline(list(failures))
        print(f"Baseline written with {len(failures)} known first-apply failure(s).")
        if replay_failures:
            print("Replay failures are never baselined:")
            for name, error in sorted(replay_failures.items()):
                print(f"  [REPLAY FAIL] {name}: {error}")
            return 1
        return 0

    baseline = load_baseline()
    new_failures = sorted(name for name in failures if name not in baseline)
    now_passing = sorted(name for name in baseline if name not in failures)

    for name, error in sorted(failures.items()):
        marker = "NEW" if name in new_failures else "known"
        print(f"  [{marker}] {name}: {error}")

    if now_passing:
        print(
            "These migrations now apply cleanly and can be removed from "
            f"{BASELINE.name}: {', '.join(now_passing)}"
        )

    if replay_failures:
        print("")
        print(f"FAIL: {len(replay_failures)} targeted migration replay(s) failed.")
        for name, error in sorted(replay_failures.items()):
            print(f"  [REPLAY FAIL] {name}: {error}")
        return 1

    if new_failures:
        print("")
        print(f"FAIL: {len(new_failures)} migration(s) that are not in the baseline failed to apply.")
        for name in new_failures:
            print(f"  - {name}")
        print("A migration must apply cleanly on a fresh database.")
        return 1

    if failures:
        print(
            f"PASS: {len(failures)} known legacy failure(s); "
            "no new migration failed to apply."
        )
    else:
        print("PASS: every migration applies cleanly.")
    return 0


if __name__ == "__main__":
    sys.exit(main())