import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from verify_trufflehog_report import evaluate


class TruffleHogReviewTests(unittest.TestCase):
    def setUp(self):
        self.reviewed = [{
            "detector_name": "Postgres",
            "detector_type": 968,
            "commit": "a" * 40,
            "file": "tests/example.py",
            "line": 10,
            "reason": "Synthetic local test URL.",
        }]
        self.record = {
            "DetectorName": "Postgres",
            "DetectorType": 968,
            "Verified": False,
            "SourceMetadata": {"Data": {"Git": {
                "commit": "a" * 40, "file": "tests/example.py", "line": 10
            }}},
        }

    def test_exact_reviewed_candidate_passes(self):
        passed, message = evaluate([self.record], self.reviewed)
        self.assertTrue(passed, message)

    def test_new_unverified_candidate_fails(self):
        changed = {**self.record, "SourceMetadata": {"Data": {"Git": {
            "commit": "b" * 40, "file": "tests/new.py", "line": 12
        }}}}
        passed, message = evaluate([changed], self.reviewed)
        self.assertFalse(passed)
        self.assertIn("unreviewed", message)

    def test_verified_secret_always_fails(self):
        verified = {**self.record, "Verified": True}
        passed, message = evaluate([verified], self.reviewed)
        self.assertFalse(passed)
        self.assertIn("verified secret", message)

    def test_missing_status_fails(self):
        malformed = {**self.record, "Verified": None}
        passed, message = evaluate([malformed], self.reviewed)
        self.assertFalse(passed)


if __name__ == "__main__":
    unittest.main()
