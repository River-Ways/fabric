import json
import tempfile
import unittest
from pathlib import Path

from convergence_provenance import ProvenanceError, source_report_hashes, validate_approved_provenance

PROJECT_URL = "https://abcdefghijklmnopqrst.supabase.co"


class ProvenanceTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        (self.root / "supabase/contract").mkdir(parents=True)
        self.generated = {
            "verification_report": "supabase/contract/verification_report.json",
            "column_drift_report": "supabase/contract/column_drift_report.json",
        }
        self.write("verification_report", {
            "target": PROJECT_URL,
            "frontend_only": False,
            "summary": {"ok": 10, "missing": 2, "drift": 1, "unknown": 0,
                        "edge_functions_missing": [], "edge_functions_unknown": [], "edge_functions_preflight_failed": []},
            "ok": [{} for _ in range(10)], "missing": [{}, {}], "drift": [{}], "unknown": [],
            "edge_functions": [{"name": "public-api", "deployed": True, "browser_referenced": True, "browser_preflight": True}],
        })
        self.write("column_drift_report", {
            "target": PROJECT_URL,
            "summary": {"probed": 4, "ok": 2, "drift": 2, "unknown": 0},
            "column_drift": [{}, {}],
        })
        hashes, _ = source_report_hashes(self.generated, self.root)
        self.approved = {"generated_from": self.generated, "generated_from_sha256": hashes}

    def tearDown(self):
        self.tmp.cleanup()

    def write(self, label, data):
        path = self.root / self.generated[label]
        path.write_text(json.dumps(data), encoding="utf-8")

    def read(self, label):
        return json.loads((self.root / self.generated[label]).read_text(encoding="utf-8"))

    def test_valid_pinned_reports_pass(self):
        validate_approved_provenance(self.approved, self.root)

    def test_missing_report_fails(self):
        (self.root / self.generated["verification_report"]).unlink()
        with self.assertRaisesRegex(ProvenanceError, "missing"):
            validate_approved_provenance(self.approved, self.root)

    def test_placeholder_target_fails(self):
        report = self.read("verification_report")
        report["target"] = "https://example.supabase.co"
        self.write("verification_report", report)
        with self.assertRaisesRegex(ProvenanceError, "placeholder"):
            source_report_hashes(self.generated, self.root)

    def test_non_supabase_host_fails(self):
        report = self.read("verification_report")
        report["target"] = "https://example.com"
        self.write("verification_report", report)
        with self.assertRaisesRegex(ProvenanceError, "canonical Supabase"):
            source_report_hashes(self.generated, self.root)

    def test_mismatched_project_targets_fail(self):
        report = self.read("column_drift_report")
        report["target"] = "https://zyxwvutsrqponmlkjihg.supabase.co"
        self.write("column_drift_report", report)
        with self.assertRaisesRegex(ProvenanceError, "different Supabase projects"):
            source_report_hashes(self.generated, self.root)

    def test_unknown_column_probe_fails(self):
        report = self.read("column_drift_report")
        report["summary"]["probed"] = 4
        report["summary"]["ok"] = 1
        report["summary"]["drift"] = 1
        report["summary"]["unknown"] = 2
        report["column_drift"] = [{}]
        self.write("column_drift_report", report)
        with self.assertRaisesRegex(ProvenanceError, "unknown"):
            source_report_hashes(self.generated, self.root)

    def test_report_change_after_approval_fails(self):
        report = self.read("verification_report")
        report["summary"]["ok"] = 11
        report["summary"]["missing"] = 1
        report["ok"].append({})
        report["missing"].pop()
        self.write("verification_report", report)
        with self.assertRaisesRegex(ProvenanceError, "changed after approval"):
            validate_approved_provenance(self.approved, self.root)

    def test_unpinned_approval_fails(self):
        self.approved.pop("generated_from_sha256")
        with self.assertRaisesRegex(ProvenanceError, "lacks generated_from_sha256"):
            validate_approved_provenance(self.approved, self.root)

    def test_non_https_target_fails(self):
        report = self.read("verification_report")
        report["target"] = "http://abcdefghijklmnopqrst.supabase.co"
        self.write("verification_report", report)
        with self.assertRaisesRegex(ProvenanceError, "canonical Supabase"):
            source_report_hashes(self.generated, self.root)

    def test_inconsistent_column_counts_fail(self):
        report = self.read("column_drift_report")
        report["summary"]["ok"] = 1
        self.write("column_drift_report", report)
        with self.assertRaisesRegex(ProvenanceError, "incomplete or inconsistent"):
            source_report_hashes(self.generated, self.root)

    def test_boolean_counts_are_not_integers(self):
        report = self.read("column_drift_report")
        report["summary"]["unknown"] = False
        self.write("column_drift_report", report)
        with self.assertRaisesRegex(ProvenanceError, "non-negative integer"):
            source_report_hashes(self.generated, self.root)

    def test_verification_boolean_count_is_not_integer(self):
        report = self.read("verification_report")
        report["summary"]["unknown"] = False
        self.write("verification_report", report)
        with self.assertRaisesRegex(ProvenanceError, "non-negative integer"):
            source_report_hashes(self.generated, self.root)

    def test_incomplete_verification_rows_fail(self):
        report = self.read("verification_report")
        report["missing"].pop()
        self.write("verification_report", report)
        with self.assertRaisesRegex(ProvenanceError, "rows do not match"):
            source_report_hashes(self.generated, self.root)

    def test_frontend_only_verification_fails(self):
        report = self.read("verification_report")
        report["frontend_only"] = True
        self.write("verification_report", report)
        with self.assertRaisesRegex(ProvenanceError, "non-frontend-only"):
            source_report_hashes(self.generated, self.root)

    def test_edge_summary_must_match_evidence_rows(self):
        report = self.read("verification_report")
        report["summary"]["edge_functions_missing"] = ["missing-fn"]
        self.write("verification_report", report)
        with self.assertRaisesRegex(ProvenanceError, "edge-function summary"):
            source_report_hashes(self.generated, self.root)

    def test_unknown_edge_deployment_fails(self):
        report = self.read("verification_report")
        report["edge_functions"][0]["deployed"] = None
        report["edge_functions"][0]["browser_preflight"] = None
        report["summary"]["edge_functions_unknown"] = ["public-api"]
        self.write("verification_report", report)
        with self.assertRaisesRegex(ProvenanceError, "deployment status is unknown"):
            source_report_hashes(self.generated, self.root)

    def test_unknown_browser_preflight_fails(self):
        report = self.read("verification_report")
        report["edge_functions"][0]["browser_preflight"] = None
        self.write("verification_report", report)
        with self.assertRaisesRegex(ProvenanceError, "browser preflight is unknown"):
            source_report_hashes(self.generated, self.root)

    def test_known_browser_preflight_failure_is_preserved(self):
        report = self.read("verification_report")
        report["edge_functions"][0]["browser_preflight"] = False
        report["summary"]["edge_functions_preflight_failed"] = ["public-api"]
        self.write("verification_report", report)
        source_report_hashes(self.generated, self.root)

    def test_path_traversal_fails(self):
        bad = {**self.generated, "verification_report": "../outside.json"}
        with self.assertRaisesRegex(ProvenanceError, "inside the repository"):
            source_report_hashes(bad, self.root)


if __name__ == "__main__":
    unittest.main()
