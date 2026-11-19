#!/usr/bin/env python3
"""Regression tests for frontend Supabase reference extraction."""
from __future__ import annotations

import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_schema_drift as scanner  # noqa: E402


def main() -> int:
    with tempfile.TemporaryDirectory(prefix="avenize-schema-drift-") as temp:
        root = Path(temp)
        src = root / "src"
        migrations = root / "migrations"
        src.mkdir()
        migrations.mkdir()

        (src / "client.ts").write_text(
            "client.storage.from('brand-assets');\n"
            "client.storage.from('meeting-captures');\n"
            "client.from('staff');\n"
            "client.rpc('create_meeting');\n"
            "client.storage.from('missing-bucket');\n",
            encoding="utf-8",
        )
        (migrations / "001_contract.sql").write_text(
            "CREATE TABLE public.staff (id uuid);\n"
            "CREATE FUNCTION public.create_meeting() RETURNS void LANGUAGE sql AS $$ SELECT; $$;\n"
            "INSERT INTO storage.buckets (id, name) VALUES ('brand-assets', 'brand-assets');\n"
            "INSERT INTO storage.buckets (id, name) VALUES ('meeting-captures', 'meeting-captures');\n",
            encoding="utf-8",
        )

        old_src, old_migrations = scanner.SRC_DIR, scanner.MIGRATIONS_DIR
        scanner.SRC_DIR, scanner.MIGRATIONS_DIR = str(src), str(migrations)
        try:
            tables, rpcs, buckets = scanner.extract_frontend_references()
            migration_tables, migration_rpcs, migration_buckets = scanner.load_migration_definitions()
        finally:
            scanner.SRC_DIR, scanner.MIGRATIONS_DIR = old_src, old_migrations

        assert "staff" in tables, tables
        assert "create_meeting" in rpcs, rpcs
        assert {"brand-assets", "meeting-captures", "missing-bucket"} <= set(buckets), buckets
        assert {"brand-assets", "meeting-captures"} <= migration_buckets, migration_buckets
        missing = set(buckets) - migration_buckets
        assert missing == {"missing-bucket"}, missing

    print("PASS: hyphenated storage bucket references are detected.")
    print("PASS: migrated buckets are recognised and missing buckets remain visible.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
