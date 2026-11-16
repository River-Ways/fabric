#!/usr/bin/env python3
"""Apply every migration and fail only on NEW failures.

Why this exists
---------------
The CI step that applies migrations used to end with a bare `echo`, so it
returned 0 no matter what psql did. A broken migration therefore still reported
success, and real breakage accumulated without anyone noticing.

The gate keeps the legacy-failure ratchet, but each migration file is now one
atomic unit. A failed file must roll back all of its statements before the
runner records the failure. The freshness check also rejects partially
initialized public schemas, not just two historical sentinel tables.
"""

from __future__ import annotations

import argparse
import json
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
    """Refuse to run if any non-extension application object exists in public.

    Checking only businesses/staff allowed a partially initialized database
    to pass the guard. Relations, routines and user-defined types all indicate
    that application DDL may already have been applied. Extension-owned objects
    are excluded using pg_depend so a clean Supabase/PostgreSQL fixture remains
    eligible for the rehearsal.
    """
    query = (
        "select count(*) from ("
        "select c.oid from pg_class c "
        "join pg_namespace n on n.oid = c.relnamespace "
        "where n.nspname = 'public' and c.relkind in ('r','p','v','m','S','f') "
        "and not exists (select 1 from pg_depend d "
        "where d.classid = 'pg_class'::regclass and d.objid = c.oid and d.deptype = 'e') "
        "union all "
        "select p.oid from pg_proc p "
        "join pg_namespace n on n.oid = p.pronamespace "
        "where n.nspname = 'public' "
        "and not exists (select 1 from pg_depend d "
        "where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e') "
        "union all "
        "select t.oid from pg_type t "
        "join pg_namespace n on n.oid = t.typnamespace "
        "where n.nspname = 'public' and t.typtype in ('b','c','d','e','r') "
        "and not exists (select 1 from pg_depend d "
        "where d.classid = 'pg_type'::regclass and d.objid = t.oid and d.deptype = 'e')"
        ") as application_objects"
    )
    result = subprocess.run(
        ["psql", "-tAc", query],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        print("Could not inspect the database connection.")
        print((result.stderr or "").strip())
        raise SystemExit(1)
    if result.stdout.strip() not in {"0"}:
        print(
            "Refusing to run: this database already contains public application objects.\n"
            "Migration checks must start from an empty application schema or the results "
            "are meaningless (and a baseline written from them could excuse real failures)."
        )
        raise SystemExit(1)


def selftest() -> int:
    """Prove per-file atomicity and fail-closed freshness checks without a database."""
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

        if failures or len(commands) != 2:
            print("FAIL: expected two successful migration invocations.", file=sys.stderr)
            return 1
        for expected, command in zip(("001_first.sql", "002_second.sql"), commands):
            if "--single-transaction" not in command:
                print(f"FAIL: migration invocation is not atomic: {command}", file=sys.stderr)
                return 1
            if "-f" not in command or not command[command.index("-f") + 1].endswith(expected):
                print(f"FAIL: migration order or file argument is wrong: {command}", file=sys.stderr)
                return 1

        failed_commands: list[list[str]] = []

        def fail_second(command: list[str], **kwargs: object) -> subprocess.CompletedProcess[str]:
            failed_commands.append(command)
            if command[-1].endswith("002_second.sql"):
                return subprocess.CompletedProcess(command, 1, stdout="", stderr="ERROR: fixture failure")
            return subprocess.CompletedProcess(command, 0, stdout="", stderr="")

        with patch.object(sys.modules[__name__], "MIGRATIONS", root), patch.object(
            subprocess, "run", side_effect=fail_second
        ):
            failures = apply_migrations()
        if list(failures) != ["002_second.sql"] or "fixture failure" not in failures["002_second.sql"]:
            print(f"FAIL: migration failure was not reported precisely: {failures}", file=sys.stderr)
            return 1

    freshness_commands: list[list[str]] = []

    def fresh_database_run(command: list[str], **kwargs: object) -> subprocess.CompletedProcess[str]:
        freshness_commands.append(command)
        return subprocess.CompletedProcess(command, 0, stdout="0\n", stderr="")

    with patch.object(subprocess, "run", side_effect=fresh_database_run):
        assert_fresh_database()

    query = freshness_commands[0][-1]
    for required in ("pg_class", "pg_proc", "pg_type", "n.nspname = 'public'", "deptype = 'e'"):
        if required not in query:
            print(f"FAIL: freshness guard omits {required!r}.", file=sys.stderr)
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
        print("FAIL: freshness guard accepted existing application objects.", file=sys.stderr)
        return 1

    def unavailable_database_run(command: list[str], **kwargs: object) -> subprocess.CompletedProcess[str]:
        return subprocess.CompletedProcess(command, 2, stdout="", stderr="connection refused")

    try:
        with patch.object(subprocess, "run", side_effect=unavailable_database_run):
            assert_fresh_database()
    except SystemExit as error:
        if error.code not in (None, 1):
            raise
    else:
        print("FAIL: freshness guard accepted an unavailable database.", file=sys.stderr)
        return 1

    print("PASS: per-file transactions, migration failure reporting and public-schema freshness checks.")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--selftest",
        action="store_true",
        help="Verify atomic migration invocation and freshness-guard contracts without PostgreSQL.",
    )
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
