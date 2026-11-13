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


# These two timestamped migrations are terminal security closures. The legacy
# zzz_* files intentionally remain in the historical replay set, but their
# older RPC definitions must not override the newer strict-membership closures.
# Keep this list explicit: adding a terminal override requires a reviewed
# explanation and a matching database regression test.
FINAL_REPLAY_MIGRATIONS = (
    "20261112235908_active_business_intelligence_membership.sql",
    "20261112235909_shared_membership_helpers_strict.sql",
)


def migration_replay_order() -> list[Path]:
    """Replay legacy files first, then the terminal active-membership closures."""
    files = sorted(MIGRATIONS.glob("*.sql"))
    by_name = {path.name: path for path in files}
    missing = [name for name in FINAL_REPLAY_MIGRATIONS if name not in by_name]
    if missing:
        raise RuntimeError(
            "Required terminal migration(s) are missing: " + ", ".join(missing)
        )
    terminal = set(FINAL_REPLAY_MIGRATIONS)
    return [path for path in files if path.name not in terminal] + [
        by_name[name] for name in FINAL_REPLAY_MIGRATIONS
    ]


def apply_migrations() -> dict[str, str]:
    """Apply the canonical replay order; return {filename: first error}."""
    failures: dict[str, str] = {}
    files = migration_replay_order()
    for path in files:
        result = subprocess.run(
            [
                "psql",
                "-v",
                "ON_ERROR_STOP=1",
                "-q",
                "-f",
                str(path),
            ],
            capture_output=True,
            text=True,
        )
        if result.returncode != 0:
            output = (result.stderr or "") + (result.stdout or "")
            first = next(
                (line.strip() for line in output.splitlines() if "ERROR" in line),
                "unknown error",
            )
            failures[path.name] = first
    return failures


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
            "select count(*) from information_schema.tables "
            "where table_schema = 'public' and table_name in ('businesses', 'staff')",
        ],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        print("Could not inspect the database connection.")
        print((result.stderr or "").strip())
        raise SystemExit(1)
    if result.stdout.strip() not in {"0"}:
        print(
            "Refusing to run: this database already contains the schema.\n"
            "Migration checks must start from an empty database or the results "
            "are meaningless (and a baseline written from them would excuse "
            "real failures)."
        )
        raise SystemExit(1)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--write-baseline",
        action="store_true",
        help="Record the current failures as the accepted baseline.",
    )
    args = parser.parse_args()

    if not MIGRATIONS.is_dir():
        print(f"No migrations directory at {MIGRATIONS}")
        return 1

    assert_fresh_database()

    total = len(sorted(MIGRATIONS.glob("*.sql")))
    failures = apply_migrations()
    print(f"Applied {total - len(failures)}/{total} migrations cleanly.")

    if args.write_baseline:
        write_baseline(list(failures))
        print(f"Baseline written with {len(failures)} known failure(s).")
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