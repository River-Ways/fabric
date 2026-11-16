#!/usr/bin/env python3
"""Apply every migration and fail only on NEW failures.

Each migration is executed as one transaction. Files that already contain one
well-formed, file-wide BEGIN/COMMIT pair keep that explicit transaction; files
without transaction control are wrapped with psql --single-transaction.
Malformed or partial transaction control is rejected before psql runs.
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MIGRATIONS = ROOT / "supabase" / "migrations"
BASELINE = Path(__file__).resolve().parent / "migration_apply_baseline.json"

_TRANSACTION_TOKEN = re.compile(
    r"\b(BEGIN|START\s+TRANSACTION|COMMIT|END\s+TRANSACTION|ROLLBACK)\b",
    re.IGNORECASE,
)
_TRANSACTION_COMMAND = re.compile(
    r"(?im)^[ \t]*(BEGIN(?:\s+(?:WORK|TRANSACTION))?|START\s+TRANSACTION|"
    r"COMMIT(?:\s+(?:WORK|TRANSACTION))?|END\s+TRANSACTION|ROLLBACK(?:\s+WORK)?)\s*;"
)


def _mask_sql_noncode(source: str) -> str:
    """Blank comments, quoted literals/identifiers and dollar-quoted bodies."""
    def blank(match: re.Match[str]) -> str:
        return "".join("\n" if char == "\n" else " " for char in match.group(0))

    # Mask dollar-quoted function/DO bodies before scanning transaction tokens:
    # PL/pgSQL BEGIN/END blocks are not migration-level transaction commands.
    source = re.sub(r"\$([A-Za-z_][A-Za-z0-9_]*)\$.*?\$\1\$", blank, source, flags=re.DOTALL)
    source = re.sub(r"\$\$.*?\$\$", blank, source, flags=re.DOTALL)
    source = re.sub(r"'(?:''|\\.|[^'])*'", blank, source, flags=re.DOTALL)
    source = re.sub(r'"(?:""|[^"])*"', blank, source, flags=re.DOTALL)
    source = re.sub(r"/\*.*?\*/", blank, source, flags=re.DOTALL)
    source = re.sub(r"--[^\n]*", blank, source)
    # psql meta-commands are not SQL transaction statements.
    source = re.sub(r"(?m)^[ \t]*\\[^\n]*", blank, source)
    return source


def _has_file_transaction(path: Path) -> bool:
    """Return True for one complete outer BEGIN/COMMIT pair; reject unsafe forms."""
    code = _mask_sql_noncode(path.read_text(encoding="utf-8"))
    tokens = [match.group(1).upper().replace(" ", "_") for match in _TRANSACTION_TOKEN.finditer(code)]
    if not tokens:
        return False

    if tokens != ["BEGIN", "COMMIT"]:
        raise ValueError(
            "expected exactly one leading BEGIN and one trailing COMMIT; "
            f"found {', '.join(tokens)}"
        )

    commands = list(_TRANSACTION_COMMAND.finditer(code))
    if len(commands) != 2:
        raise ValueError("transaction commands must be standalone BEGIN; and COMMIT; statements")

    prefix = code[: commands[0].start()]
    suffix = code[commands[1].end() :]
    if prefix.strip() or suffix.strip():
        raise ValueError("SQL statements exist outside the explicit transaction")

    return True


def apply_migrations() -> dict[str, str]:
    """Apply each migration in filename order; return {filename: first error}."""
    failures: dict[str, str] = {}
    files = sorted(MIGRATIONS.glob("*.sql"))
    for path in files:
        try:
            explicit_transaction = _has_file_transaction(path)
        except (OSError, UnicodeError, ValueError) as error:
            failures[path.name] = f"unsafe transaction control: {error}"
            continue

        command = ["psql", "-v", "ON_ERROR_STOP=1", "-q"]
        if not explicit_transaction:
            command.append("--single-transaction")
        command.extend(["-f", str(path)])

        result = subprocess.run(command, capture_output=True, text=True)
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
    """Refuse to run if any non-extension application object exists in public."""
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
    result = subprocess.run(["psql", "-tAc", query], capture_output=True, text=True)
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
    """Test transaction classification and freshness guards without PostgreSQL."""
    import tempfile
    from unittest.mock import patch

    with tempfile.TemporaryDirectory() as directory:
        root = Path(directory)
        (root / "001_implicit.sql").write_text("SELECT 1;\n")
        (root / "002_explicit.sql").write_text(
            "-- A file-wide transaction.\nBEGIN;\nSELECT 2;\nCOMMIT;\n"
        )
        (root / "003_dollar_body.sql").write_text(
            "DO $$\nBEGIN\n  PERFORM 3;\nEND\n$$;\n"
            "-- BEGIN; in a comment is not transaction control.\n"
        )
        (root / "004_unclosed.sql").write_text("BEGIN;\nSELECT 4;\n")
        (root / "005_after_commit.sql").write_text("BEGIN;\nSELECT 5;\nCOMMIT;\nSELECT 6;\n")
        (root / "006_rollback.sql").write_text("BEGIN;\nSELECT 7;\nROLLBACK;\n")

        if _has_file_transaction(root / "001_implicit.sql"):
            print("FAIL: implicit migration was misclassified.", file=sys.stderr)
            return 1
        if not _has_file_transaction(root / "002_explicit.sql"):
            print("FAIL: explicit transaction was not recognized.", file=sys.stderr)
            return 1
        if _has_file_transaction(root / "003_dollar_body.sql"):
            print("FAIL: PL/pgSQL BEGIN was misclassified as transaction control.", file=sys.stderr)
            return 1

        commands: list[list[str]] = []

        def fake_run(command: list[str], **kwargs: object) -> subprocess.CompletedProcess[str]:
            commands.append(command)
            return subprocess.CompletedProcess(command, 0, stdout="", stderr="")

        with patch.object(sys.modules[__name__], "MIGRATIONS", root), patch.object(
            subprocess, "run", side_effect=fake_run
        ):
            failures = apply_migrations()

        if len(commands) != 3:
            print(f"FAIL: expected 3 executable files, got {len(commands)}.", file=sys.stderr)
            return 1
        if "--single-transaction" not in commands[0]:
            print("FAIL: implicit migration was not wrapped atomically.", file=sys.stderr)
            return 1
        if "--single-transaction" in commands[1]:
            print("FAIL: explicit transaction migration was double-wrapped.", file=sys.stderr)
            return 1
        if "--single-transaction" not in commands[2]:
            print("FAIL: dollar-quoted PL/pgSQL migration was not wrapped atomically.", file=sys.stderr)
            return 1
        if set(failures) != {"004_unclosed.sql", "005_after_commit.sql", "006_rollback.sql"}:
            print(f"FAIL: malformed transaction files were not rejected: {failures}", file=sys.stderr)
            return 1

        def fail_third(command: list[str], **kwargs: object) -> subprocess.CompletedProcess[str]:
            if command[-1].endswith("003_dollar_body.sql"):
                return subprocess.CompletedProcess(command, 1, stdout="", stderr="ERROR: fixture failure")
            return subprocess.CompletedProcess(command, 0, stdout="", stderr="")

        with patch.object(sys.modules[__name__], "MIGRATIONS", root), patch.object(
            subprocess, "run", side_effect=fail_third
        ):
            failures = apply_migrations()
        if "fixture failure" not in failures.get("003_dollar_body.sql", ""):
            print(f"FAIL: psql failure was not reported: {failures}", file=sys.stderr)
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

    print("PASS: implicit/explicit transaction handling, malformed-file rejection and freshness guards.")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--selftest",
        action="store_true",
        help="Verify migration transaction handling and freshness contracts without PostgreSQL.",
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
