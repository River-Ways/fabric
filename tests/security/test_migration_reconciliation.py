import tempfile
import unittest
from pathlib import Path

from scripts.reconcile_supabase_migrations import (
    ARCHIVE_HEADER_END,
    archive_payload,
    git_blob_sha,
    normalize_name,
    reconcile,
)


class MigrationReconciliationTests(unittest.TestCase):
    def test_git_blob_sha_uses_git_blob_header(self):
        import hashlib
        content = b"select 1;"
        expected = hashlib.sha1(b"blob 9\0" + content).hexdigest()
        self.assertEqual(git_blob_sha(content), expected)

    def test_normalize_name_is_only_a_candidate_hint(self):
        self.assertEqual(
            normalize_name("20260817110000_presence_field_schema.sql"),
            "presence_field_schema",
        )
        self.assertEqual(normalize_name("m001_initial_schema.sql"), "initial_schema")

    def test_exact_content_match_is_distinct_from_name_match(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            migrations = root / "migrations"
            archive = root / "archive"
            migrations.mkdir()
            archive.mkdir()
            content = b"select 1;"
            (migrations / "20260101000000_example.sql").write_bytes(content)
            (archive / "20260101000001_archived.sql.txt").write_text(
                "-- ARCHIVAL COPY ONLY --\n" + ARCHIVE_HEADER_END + "select 2;",
                encoding="utf-8",
            )
            rows = [
                {
                    "version": "20260101000000",
                    "name": "example",
                    "statement_count": 1,
                    "git_blob_sha": git_blob_sha(content),
                },
                {
                    "version": "20260101000001",
                    "name": "archived",
                    "statement_count": 1,
                    "git_blob_sha": git_blob_sha(b"select 2;"),
                },
                {
                    "version": "20260101000002",
                    "name": "example",
                    "statement_count": 1,
                    "git_blob_sha": "0" * 40,
                },
                {
                    "version": "20260101000003",
                    "name": "no_source",
                    "statement_count": 0,
                    "git_blob_sha": None,
                },
            ]
            report = reconcile(rows, migrations, archive)
            self.assertEqual(report["summary"]["exact_content_match_ledger_rows"], 1)
            self.assertEqual(report["summary"]["archived_content_match_ledger_rows"], 1)
            self.assertEqual(report["summary"]["same_name_but_content_differs_rows"], 1)
            self.assertEqual(report["summary"]["empty_statement_ledger_rows"], 1)
            self.assertEqual(
                report["summary"]["repo_files_not_byte_identical_to_any_ledger_payload"],
                0,
            )

    def test_archive_requires_archival_header(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "bad.sql.txt"
            path.write_text("select 1;", encoding="utf-8")
            with self.assertRaises(ValueError):
                archive_payload(path)


if __name__ == "__main__":
    unittest.main()
