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


def apply_migrations() -> dict[str, str]:
    """Apply each migration in filename order; return {filename: first error}."""
    failures: dict[str, str] = {}
    files = sorted(MIGRATIONS.glob("*.sql"))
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
    """Refuse to run when non-extension public application relations already exist.

    Checking only two sentinel tables allowed a partially initialized database
    to pass the guard when those particular tables were absent. Replaying onto
    any existing application schema can produce misleading failures and an
    unsafe baseline, so inspect the public table, view, foreign-table, and sequence surface instead.
    Extension-owned relations are excluded because they are provisioned by the
    database image rather than by this migration chain.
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
            "Refusing to run: this database already contains the schema.\n"
            "Migration checks must start from an empty database or the results "
            "are meaningless (and a baseline written from them would excuse "
            "real failures)."
        )
        raise SystemExit(1)


def selftest() -> int:
    """Prove every migration file is applied atomically by the rehearsal runner."""
    import tempfile
    from unittest.mock import patch

    with tempfile.TemporaryDirectory() as directory:
        root = Path(directory)
        (root / "001_first.sql").write_text("SELECT 1;")
        (root / "002_second.sql").write_text("SELECT 2;")
        commands: list[list[str]] = []

        def fake_run(command: list[str], **kwargs: object) -> subprocess.CompletedProcess[str]:
            commands.append(command)
            return subprocess.CompletedProcess(command, 0, stdout="", stderr="")

        with patch.object(sys.modules[__name__], "MIGRATIONS", root), patch.object(
            subprocess, "run", side_effect=fake_run
        ):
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

    # The freshness guard must reject any pre-existing public application
    # table, not just a pair of historical sentinel names.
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
    if "'r', 'p', 'v', 'm', 'f', 'S'" not in query:
        print("FAIL: freshness guard does not inspect all application relation kinds.", file=sys.stderr)
        return 1
    if "deptype = 'e'" not in query:
        print("FAIL: freshness guard does not exclude extension-owned relations.", file=sys.stderr)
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
        print("FAIL: freshness guard accepted a database with an existing public table.", file=sys.stderr)
        return 1

    print("PASS: migrations are atomic and the rehearsal refuses pre-existing public application tables.")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--selftest", action="store_true",
                        help="verify the migration runner uses one transaction per file")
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