import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

from verify_staging_migration_history import (
    compare_versions,
    is_staging_database_url,
    local_versions,
)


class StagingMigrationHistoryTests(unittest.TestCase):
    def test_accepts_dedicated_direct_connection(self):
        self.assertTrue(
            is_staging_database_url(
                "postgresql://postgres:secret@db.dirvyyngmsmphtgvkjoh.supabase.co:5432/postgres"
            )
        )

    def test_accepts_dedicated_pooler_identity(self):
        self.assertTrue(
            is_staging_database_url(
                "postgresql://postgres.dirvyyngmsmphtgvkjoh:secret@aws-0-eu-west-1.pooler.supabase.com:5432/postgres"
            )
        )

    def test_rejects_production_project(self):
        self.assertFalse(
            is_staging_database_url(
                "postgresql://postgres:secret@db.kgsgqvatyleetyquffya.supabase.co:5432/postgres"
            )
        )

    def test_rejects_non_postgres_url(self):
        self.assertFalse(is_staging_database_url("https://dirvyyngmsmphtgvkjoh.supabase.co"))

    def test_detects_missing_and_extra_versions(self):
        missing, extra = compare_versions(["001", "002", "003"], ["001", "004"])
        self.assertEqual(missing, ["002", "003"])
        self.assertEqual(extra, ["004"])

    def test_exact_history_has_no_drift(self):
        self.assertEqual(compare_versions(["001", "002"], ["002", "001"]), ([], []))

    def test_rejects_unparseable_migration_filename(self):
        with TemporaryDirectory() as directory:
            Path(directory, "not-a-timestamp.sql").write_text("SELECT 1;")
            with self.assertRaisesRegex(ValueError, "14-digit timestamp"):
                local_versions(Path(directory))


if __name__ == "__main__":
    unittest.main()
