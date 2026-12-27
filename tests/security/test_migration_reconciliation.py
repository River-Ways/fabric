import tempfile
import unittest
from pathlib import Path

from scripts.reconcile_supabase_migrations import git_blob_sha, normalize_name, reconcile


class MigrationReconciliationTests(unittest.TestCase):
    def test_git_blob_sha_uses_git_blob_header(self):
        import hashlib
        content = b"select 1;"
        expected = hashlib.sha1(b"blob 9\\0" + content).hexdigest()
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
            content = b"select 1;"
            (root / "20260101000000_example.sql").write_bytes(content)
            rows = [
                {
                    "version": "20260101000000",
                    "name": "example",
                    "statement_count": 1,
                    "git_blob_sha": git_blob_sha(content),
                },
                {
                    "version": "20260101000001",
                    "name": "example",
                    "statement_count": 1,
                    "git_blob_sha": "0" * 40,
                },
                {
                    "version": "20260101000002",
                    "name": "no_source",
                    "statement_count": 0,
                    "git_blob_sha": None,
                },
            ]
            report = reconcile(rows, root)
            self.assertEqual(report["summary"]["exact_content_match_ledger_rows"], 1)
            self.assertEqual(report["summary"]["same_name_but_content_differs_rows"], 1)
            self.assertEqual(report["summary"]["empty_statement_ledger_rows"], 1)
            self.assertEqual(
                report["summary"]["repo_files_not_byte_identical_to_any_ledger_payload"],
                0,
            )


if __name__ == "__main__":
    unittest.main()
