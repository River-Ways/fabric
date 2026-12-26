"""Regression tests for the canonical Avenize governance report."""
import unittest

from avenize_governance import compute
from checks import CHECKS


class GovernanceSeverityCountTests(unittest.TestCase):
    def test_failures_are_counted_using_each_rules_own_severity(self):
        rules_by_severity = {}
        for rule_id, meta in CHECKS.items():
            rules_by_severity.setdefault(meta["severity"], rule_id)
        severities = list(rules_by_severity)
        self.assertGreaterEqual(len(severities), 2, "test requires at least two rule severities")

        first, second = severities[:2]
        failed_rules = {rules_by_severity[first], rules_by_severity[second]}
        results = {
            rule_id: {
                "status": "FAIL" if rule_id in failed_rules else "PASS",
                "blocking": False,
            }
            for rule_id in CHECKS
        }

        verdict = compute(results)
        self.assertEqual(verdict["severity_counts"][first], 1)
        self.assertEqual(verdict["severity_counts"][second], 1)
        self.assertEqual(sum(verdict["severity_counts"].values()), 2)


if __name__ == "__main__":
    unittest.main()
