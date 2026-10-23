"""Offline negative controls for stale/ambiguous production convergence scope.

No production credentials, no database access, and no writes beyond temporary
files when explicitly invoked through the CLI.
"""
from __future__ import annotations

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
from check_convergence_scope_coverage import assess  # noqa: E402

PROJECT = "kgsgqvatyleetyquffya"


def object_(name: str, kind: str = "table") -> dict:
    return {"name": name, "kind": kind}


def fixture() -> tuple[dict, dict]:
    report = {
        "target": f"https://{PROJECT}.supabase.co",
        "summary": {
            "missing": 2, "drift": 1, "unknown": 0,
            "edge_functions_missing": [],
        },
        "missing": [object_("api_usage"), object_("attendance_summary", "function")],
        "drift": [object_("save_meeting_decision", "function")],
        "unknown": [],
    }
    items = [
        {"issue": "MISSING_OBJECT", "kind": "table", "name": "api_usage",
         "defined_in": "a.sql"},
        {"issue": "MISSING_OBJECT", "kind": "function", "name": "attendance_summary",
         "defined_in": "b.sql"},
        {"issue": "SIGNATURE_DRIFT", "kind": "function", "name": "save_meeting_decision",
         "defined_in": "c.sql"},
    ]
    plan = {
        "summary": {"missing_objects": 2, "signature_drift": 1, "reviewed_apply_migrations": 3},
        "items": items,
        "reviewed_apply_set": ["a.sql", "b.sql", "c.sql"],
    }
    return plan, report


class ScopeGate(unittest.TestCase):
    def test_aligned_scope_is_not_release_approval(self):
        plan, report = fixture()
        self.assertEqual(assess(plan, report, PROJECT), [])

    def test_wrong_project_fails(self):
        plan, report = fixture()
        report["target"] = "https://sbkgpisgkuhbalsxqkdr.supabase.co"
        self.assertTrue(any("WRONG PROJECT" in p for p in assess(plan, report, PROJECT)))

    def test_wrong_project_with_expected_ref_only_in_query_fails(self):
        plan, report = fixture()
        report["target"] = (
            "https://sbkgpisgkuhbalsxqkdr.supabase.co"
            "?source=kgsgqvatyleetyquffya"
        )
        self.assertTrue(any("WRONG PROJECT" in p for p in assess(plan, report, PROJECT)))

    def test_report_count_does_not_match_array(self):
        plan, report = fixture()
        report["summary"]["missing"] = 100
        self.assertTrue(any("INCONSISTENT" in p for p in assess(plan, report, PROJECT)))

    def test_stale_plan_18_for_100_live_objects_fails(self):
        plan, report = fixture()
        extra = [object_(f"required_{i:03}") for i in range(98)]
        report["missing"].extend(extra)
        report["summary"]["missing"] = 100
        failures = assess(plan, report, PROJECT)
        self.assertTrue(any("98 live objects not in plan" in p for p in failures))
        self.assertTrue(any("PLAN SUMMARY STALE" in p for p in failures))

    def test_equal_counts_but_wrong_names_fails(self):
        plan, report = fixture()
        report["missing"][0]["name"] = "another_required_table"
        self.assertTrue(any("MISSING_OBJECT" in p for p in assess(plan, report, PROJECT)))

    def test_signature_drift_unmapped_fails(self):
        plan, report = fixture()
        report["drift"][0]["name"] = "record_financial_audit"
        self.assertTrue(any("SIGNATURE_DRIFT" in p for p in assess(plan, report, PROJECT)))

    def test_unreachable_objects_block_even_if_migration_items_match(self):
        plan, report = fixture()
        report["unknown"] = [object_("hidden_function", "function")]
        report["summary"]["unknown"] = 1
        self.assertTrue(any("NOT CLASSIFIED" in p for p in assess(plan, report, PROJECT)))

    def test_missing_edge_function_blocks(self):
        plan, report = fixture()
        report["summary"]["edge_functions_missing"] = ["export-business-data"]
        self.assertTrue(any("EDGE FUNCTIONS" in p for p in assess(plan, report, PROJECT)))

    def test_forged_plan_summary_does_not_mask_wrong_items(self):
        plan, report = fixture()
        plan["items"] = plan["items"][:1]
        self.assertTrue(any("MISSING_OBJECT" in p for p in assess(plan, report, PROJECT)))

    def test_missing_report_arrays_block(self):
        plan, report = fixture()
        report.pop("unknown")
        self.assertTrue(any("missing array" in p for p in assess(plan, report, PROJECT)))

    def test_definer_provenance_required(self):
        plan, report = fixture()
        plan["items"][0]["defined_in"] = ""
        self.assertTrue(any("UNMAPPED" in p for p in assess(plan, report, PROJECT)))


if __name__ == "__main__":
    unittest.main()
