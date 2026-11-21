"""Regression tests for governance severity aggregation."""
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import avenize_governance as governance  # noqa: E402

class GovernanceSeverityCountsTests(unittest.TestCase):
    def test_failed_and_unknown_rules_are_counted_by_their_own_severity(self):
        metadata = {
            "test.p0": {"severity": "P0", "summary": "critical", "blocking": True},
            "test.p1": {"severity": "P1", "summary": "high", "blocking": True},
            "test.p2": {"severity": "P2", "summary": "medium", "blocking": False},
            "test.p3": {"severity": "P3", "summary": "low", "blocking": False},
            "test.p4": {"severity": "P4", "summary": "info", "blocking": False},
        }
        results = {
            "test.p0": {"status": "FAIL", "blocking": True},
            "test.p1": {"status": "UNKNOWN", "blocking": True},
            "test.p2": {"status": "FAIL", "blocking": False},
            "test.p3": {"status": "UNKNOWN", "blocking": False},
            "test.p4": {"status": "PASS", "blocking": False},
        }
        with patch.dict(governance.CHECKS, metadata, clear=True):
            verdict = governance.compute(results)
        self.assertEqual(verdict["severity_counts"], {"P0": 1, "P1": 1, "P2": 1, "P3": 1, "P4": 0})
        self.assertEqual(verdict["result"], "RELEASE BLOCKED")

    def test_all_pass_results_produce_zero_severity_counts(self):
        metadata = {
            "test.p0": {"severity": "P0", "summary": "critical", "blocking": True},
            "test.p3": {"severity": "P3", "summary": "low", "blocking": False},
        }
        results = {
            "test.p0": {"status": "PASS", "blocking": True},
            "test.p3": {"status": "PASS", "blocking": False},
        }
        with patch.dict(governance.CHECKS, metadata, clear=True):
            verdict = governance.compute(results)
        self.assertEqual(verdict["severity_counts"], {"P0": 0, "P1": 0, "P2": 0, "P3": 0, "P4": 0})
        self.assertEqual(verdict["result"], "RELEASE APPROVED")

if __name__ == "__main__":
    unittest.main()
