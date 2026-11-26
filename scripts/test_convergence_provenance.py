import hashlib
import json
import tempfile
import unittest
from pathlib import Path

from convergence_provenance import ProvenanceError, source_report_hashes, validate_approved_provenance


class ProvenanceTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        (self.root / "supabase/contract").mkdir(parents=True)
        self.generated = {
            "verification_report": "supabase/contract/verification_report.json",
            "column_drift_report": "supabase/contract/column_drift_report.json",
        }
        self.write("verification_report", {"target": "https://tenant.supabase.co", "summary": {"ok": 10, "missing": 2, "drift": 1, "unknown": 0}})
        self.write("column_drift_report", {"target": "https://tenant.supabase.co", "summary": {"probed": 4, "ok": 2, "drift": 2, "unknown": 0}})
        hashes, _ = source_report_hashes(self.generated, self.root)
        self.approved = {"generated_from": self.generated, "generated_from_sha256": hashes}

    def tearDown(self):
        self.tmp.cleanup()

    def write(self, label, data):
        path = self.root / self.generated[label]
        path.write_text(json.dumps(data), encoding="utf-8")

    def test_valid_pinned_reports_pass(self):
        validate_approved_provenance(self.approved, self.root)

    def test_missing_report_fails(self):
        (self.root / self.generated["verification_report"]).unlink()
        with self.assertRaisesRegex(ProvenanceError, "missing"):
            validate_approved_provenance(self.approved, self.root)

    def test_invalid_utf8_report_fails(self):
        path = self.root / self.generated["verification_report"]
        path.write_bytes(b"\\xff\\xfe")
        with self.assertRaisesRegex(ProvenanceError, "unreadable or invalid JSON"):
            source_report_hashes(self.generated, self.root)

    def test_placeholder_target_fails(self):
        self.write("verification_report", {"target": "https://example.supabase.co", "summary": {"unknown": 0}})
        with self.assertRaisesRegex(ProvenanceError, "placeholder"):
            source_report_hashes(self.generated, self.root)

    def test_mismatched_report_targets_fail(self):
        self.write("column_drift_report", {"target": "https://different-project.supabase.co", "summary": {"probed": 4, "ok": 2, "drift": 2, "unknown": 0}})
        with self.assertRaisesRegex(ProvenanceError, "different database projects"):
            source_report_hashes(self.generated, self.root)

    def test_boolean_probe_counts_fail(self):
        self.write("column_drift_report", {"target": "https://tenant.supabase.co", "summary": {"probed": True, "ok": 2, "drift": 2, "unknown": 0}})
        with self.assertRaisesRegex(ProvenanceError, "non-negative integers"):
            source_report_hashes(self.generated, self.root)

    def test_unknown_column_probe_fails(self):
        self.write("column_drift_report", {"target": "https://tenant.supabase.co", "summary": {"probed": 4, "ok": 1, "drift": 1, "unknown": 2}})
        with self.assertRaisesRegex(ProvenanceError, "unknown"):
            source_report_hashes(self.generated, self.root)

    def test_report_change_after_approval_fails(self):
        self.write("verification_report", {"target": "https://tenant.supabase.co", "summary": {"ok": 11, "missing": 1, "drift": 1, "unknown": 0}})
        with self.assertRaisesRegex(ProvenanceError, "changed after approval"):
            validate_approved_provenance(self.approved, self.root)

    def test_unpinned_approval_fails(self):
        self.approved.pop("generated_from_sha256")
        with self.assertRaisesRegex(ProvenanceError, "lacks generated_from_sha256"):
            validate_approved_provenance(self.approved, self.root)

    def test_non_https_target_fails(self):
        self.write("verification_report", {"target": "http://tenant.supabase.co", "summary": {"unknown": 0}})
        with self.assertRaisesRegex(ProvenanceError, "placeholder"):
            source_report_hashes(self.generated, self.root)

    def test_inconsistent_column_counts_fail(self):
        self.write("column_drift_report", {"target": "https://tenant.supabase.co", "summary": {"probed": 4, "ok": 1, "drift": 1, "unknown": 0}})
        with self.assertRaisesRegex(ProvenanceError, "incomplete or inconsistent"):
            source_report_hashes(self.generated, self.root)

    def test_path_traversal_fails(self):
        bad = {**self.generated, "verification_report": "../outside.json"}
        with self.assertRaisesRegex(ProvenanceError, "inside the repository"):
            source_report_hashes(bad, self.root)


if __name__ == "__main__":
    unittest.main()
