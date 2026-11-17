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
    """Refuse to run against a database that already has migrations applied.

    Applying the whole chain on top of an existing database reports failures
    that are artifacts of re-running DDL (objects already exist, policies
    replaced), not real defects. Baselining those would permanently excuse
    genuine breakage -- which is how the original false-green started.
    """
    result = subprocess.run(
        [
            "psql",
            "-tAc",
            "select count(*) from pg_class c "
            "join pg_namespace n on n.oid = c.relnamespace "
            "where n.nspname = 'public' and c.relkind in ('r', 'p', 'v', 'm') "
            "and not exists ("
            "  select 1 from pg_depend d "
            "  where d.classid = 'pg_class'::regclass "
            "    and d.objid = c.oid and d.deptype = 'e'"
            ") ",
        ],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        print("Could not inspect the database connection.")
        print((result.stderr or "").strip())
        raise SystemExit(1)
    if result.stdout.strip() != "0":
        print(
            "Refusing to run: the public schema already contains "
            f"{result.stdout.strip() or 'an unknown number of'} non-extension "
            "tables or views.\n"
            "Migration checks must start from an empty public schema (apart "
            "from extension-owned objects), or replay failures could be "
            "misclassified and permanently excused by the legacy baseline."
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