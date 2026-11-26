#!/usr/bin/env python3
"""Read-only gate: staging must have every migration in this checkout applied.

This check never applies, repairs, resets, or marks migrations as applied.
It refuses connection strings that do not identify the dedicated
avenize-staging Supabase project, then compares the local migration timestamp
set with supabase_migrations.schema_migrations on that database.
"""
from __future__ import annotations

import os
import re
import subprocess
import sys
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parent.parent
MIGRATIONS = ROOT / "supabase" / "migrations"
STAGING_PROJECT_REF = "dirvyyngmsmphtgvkjoh"
VERSION_PATTERN = re.compile(r"^(\d{14})_.*\.sql$")


def is_staging_database_url(value: str) -> bool:
    try:
        parsed = urlsplit(value)
    except ValueError:
        return False
    if parsed.scheme not in {"postgres", "postgresql"}:
        return False
    identity = f"{parsed.hostname or ''} {parsed.username or ''}".lower()
    return STAGING_PROJECT_REF in identity


def local_versions(directory: Path = MIGRATIONS) -> list[str]:
    versions = []
    files = sorted(directory.glob("*.sql"))
    if not files:
        raise ValueError("No SQL migrations were found.")
    for path in files:
        match = VERSION_PATTERN.match(path.name)
        if not match:
            raise ValueError(f"Migration filename has no 14-digit timestamp: {path.name}")
        versions.append(match.group(1))
    if len(versions) != len(set(versions)):
        raise ValueError("Duplicate local migration timestamps were found.")
    return versions


def compare_versions(local: list[str], remote: list[str]) -> tuple[list[str], list[str]]:
    local_set, remote_set = set(local), set(remote)
    return sorted(local_set - remote_set), sorted(remote_set - local_set)


def main() -> int:
    db_url = os.environ.get("AVENIZE_STAGING_DB_URL", "").strip()
    if not db_url:
        print("FAIL: AVENIZE_STAGING_DB_URL is not configured.")
        return 2
    if not is_staging_database_url(db_url):
        print("FAIL: database URL does not identify the dedicated avenize-staging project.")
        return 2

    try:
        expected = local_versions()
    except (OSError, ValueError) as error:
        print(f"FAIL: local migration inventory is invalid: {error}")
        return 2

    query = (
        "SELECT version::text "
        "FROM supabase_migrations.schema_migrations "
        "ORDER BY version;"
    )
    try:
        result = subprocess.run(
            [
                "psql", "--no-psqlrc", "--tuples-only", "--no-align",
                "--set", "ON_ERROR_STOP=1", "--dbname", db_url,
                "--command", query,
            ],
            check=False,
            capture_output=True,
            text=True,
            timeout=60,
        )
    except (OSError, subprocess.TimeoutExpired) as error:
        print(f"FAIL: could not run the read-only staging migration probe: {error.__class__.__name__}")
        return 2

    if result.returncode != 0:
        print("FAIL: staging migration history could not be read; no schema changes were made.")
        if result.stderr:
            # Do not print the command or connection URL. PostgreSQL error text
            # is useful, but redact common URL-shaped values defensively.
            print(re.sub(r"postgres(?:ql)?://\S+", "[redacted connection string]", result.stderr.strip()))
        return 2

    remote = [line.strip() for line in result.stdout.splitlines() if line.strip()]
    if len(remote) != len(set(remote)):
        print("FAIL: duplicate migration versions exist in staging history.")
        return 2

    missing, extra = compare_versions(expected, remote)
    if missing or extra:
        print(
            f"FAIL: staging migration history differs from this checkout "
            f"(local={len(expected)}, remote={len(remote)})."
        )
        if missing:
            print(f"  Not applied in staging: {len(missing)}")
            for version in missing[:20]:
                print(f"    - {version}")
        if extra:
            print(f"  Present only in staging: {len(extra)}")
            for version in extra[:20]:
                print(f"    - {version}")
        print("No migrations were applied, repaired, reset, or marked as complete.")
        return 1

    print(f"PASS: all {len(expected)} repository migrations are recorded in staging history.")
    print("NOTE: migration-history parity is not a substitute for schema, RLS, RPC, and browser verification.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
