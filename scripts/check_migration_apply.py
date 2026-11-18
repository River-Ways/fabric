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
                "--single-transaction",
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
    """Refuse to run when any public application relation already exists.

    A pair of sentinel tables is not enough: a partially initialized database
    can lack those two tables while containing other application objects.
    Inspect tables, views, foreign tables and sequences, excluding objects
    owned by extensions installed by the database image.
    """
    result = subprocess.run(
        [
            "psql",
            "-tAc",
            "select count(*) from pg_class c "
            "join pg_namespace n on n.oid = c.relnamespace "
            "where n.nspname = 'public' and c.relkind in ('r', 'p', 'v', 'm', 'f', 'S') "
            "and not exists ("
            "select 1 from pg_depend d "
            "where d.classid = 'pg_class'::regclass "
            "and d.objid = c.oid and d.deptype = 'e'"
            ")",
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
            "Refusing to run: this database already contains public application relations.\n"
            "Migration checks must start from an empty database or the results "
            "are meaningless (and a baseline written from them could excuse "
            "real failures)."
        )
        raise SystemExit(1)


def selftest() -> int:
    """Prove migration invocations are atomic and the freshness guard is fail-closed."""
    import tempfile
    from unittest.mock import patch

    with tempfile.TemporaryDirectory() as directory:
        root = Path(directory)
        (root / "001_first.sql").write_text("SELECT 1;\n")
        (root / "002_second.sql").write_text("SELECT 2;\n")
        commands: list[list[str]] = []

        def fake_run(command: list[str], **kwargs: object) -> subprocess.CompletedProcess[str]:
            commands.append(command)
            return subprocess.CompletedProcess(command, 0, stdout="", stderr="")

        with patch.object(sys.modules[__name__], "MIGRATIONS", root), patch.object(
            sys.modules[__name__], "migration_replay_order", lambda: sorted(root.glob("*.sql"))
        ), patch.object(subprocess, "run", side_effect=fake_run):
            failures = apply_migrations()

        if failures:
            print(f"FAIL: unexpected migration failures: {failures}", file=sys.stderr)
            return 1
        if len(commands) != 2:
            print(f"FAIL: expected 2 migration invocations, got {len(commands)}", file=sys.stderr)
            return 1
        for command in commands:
            if "--single-transaction" not in command:
                print(f"FAIL: migration invocation is not atomic: {command}", file=sys.stderr)
                return 1
            if "-f" not in command or not command[command.index("-f") + 1].endswith(".sql"):
                print(f"FAIL: migration file argument missing: {command}", file=sys.stderr)
                return 1

    freshness_commands: list[list[str]] = []

    def fresh_database_run(command: list[str], **kwargs: object) -> subprocess.CompletedProcess[str]:
        freshness_commands.append(command)
        return subprocess.CompletedProcess(command, 0, stdout="0\n", stderr="")

    with patch.object(subprocess, "run", side_effect=fresh_database_run):
        assert_fresh_database()

    query = freshness_commands[0][-1]
    if "pg_class" not in query or "n.nspname = 'public'" not in query:
        print("FAIL: freshness guard does not inspect the public relation catalog.", file=sys.stderr)
        return 1
    if "'r', 'p', 'v', 'm', 'f', 'S'" not in query or "deptype = 'e'" not in query:
        print("FAIL: freshness guard does not inspect relation kinds or exclude extension-owned objects.", file=sys.stderr)
        return 1

    def existing_database_run(command: list[str], **kwargs: object) -> subprocess.CompletedProcess[str]:
        return subprocess.CompletedProcess(command, 0, stdout="1\n", stderr="")

    try:
        with patch.object(subprocess, "run", side_effect=existing_database_run):
            assert_fresh_database()
    except SystemExit as error:
        if error.code not in (None, 1):
            raise
    else:
        print("FAIL: freshness guard accepted an existing public application relation.", file=sys.stderr)
        return 1

    print("PASS: migrations are atomic and the rehearsal refuses pre-existing public application relations.")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--selftest", action="store_true", help="verify atomic migration application and the empty-database guard")
    parser.add_argument(
        "--write-baseline",
        action="store_true",
        help="Record the current failures as the accepted baseline.",
    )
    args = parser.parse_args()

    if args.selftest:
        return selftest()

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