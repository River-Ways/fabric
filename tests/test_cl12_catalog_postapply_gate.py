"""Regression controls for object/signature post-apply catalog SQL generator.

No DB connection: generated statements must be executed separately on PG17.
"""
import importlib.util
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[1] / "scripts" / "generate_cl12_catalog_postapply_gate.py"
spec = importlib.util.spec_from_file_location("cl12_catalog", SCRIPT)
assert spec and spec.loader
tool = importlib.util.module_from_spec(spec)
spec.loader.exec_module(tool)

PROJECT = "kgsgqvatyleetyquffya"


def evidence():
    report = {
        "target": f"https://{PROJECT}.supabase.co",
        "summary": {"missing": 3, "unknown": 109},
        "missing": [
            {"kind": "function", "name": "feature_activation"},
            {"kind": "table", "name": "budget_allocations"},
            {"kind": "view", "name": "unified_report"},
        ],
        "unknown": [
            {"kind": "function", "name": "not_classified"}
        ],
    }
    contract = {"objects": [
        {"kind": "function", "name": "feature_activation",
         "signatures": ["p_business_id uuid"]},
        {"kind": "table", "name": "budget_allocations"},
        {"kind": "view", "name": "unified_report"},
    ]}
    return report, contract


class PostapplyGate(unittest.TestCase):
    def test_generates_all_three_kinds_and_exact_function_arguments(self):
        report, contract = evidence()
        sql = tool.generate(report, contract, PROJECT)
        self.assertIn("('function', 'feature_activation', 'p_business_id uuid')", sql)
        self.assertIn("('table', 'budget_allocations', '')", sql)
        self.assertIn("('view', 'unified_report', '')", sql)
        self.assertIn("pg_get_function_identity_arguments(p.oid)=obj.identity_args", sql)
        self.assertIn("RLS disabled", sql)
        self.assertIn("extra/missing public.% function overload", sql)
        self.assertNotIn("not_classified", sql)

    def test_missing_signature_is_rejected(self):
        report, contract = evidence()
        contract["objects"][0]["signatures"] = []
        with self.assertRaisesRegex(ValueError, "no verified argument signatures"):
            tool.generate(report, contract, PROJECT)

    def test_missing_object_not_in_contract_is_rejected(self):
        report, contract = evidence()
        report["missing"][0]["name"] = "forbidden_function"
        with self.assertRaisesRegex(ValueError, "missing from canonical contract"):
            tool.generate(report, contract, PROJECT)

    def test_duplicate_missing_name_kind_rejected(self):
        report, contract = evidence()
        report["missing"].append(report["missing"][0].copy())
        report["summary"]["missing"] = 4
        with self.assertRaisesRegex(ValueError, "duplicate MISSING object"):
            tool.generate(report, contract, PROJECT)

    def test_duplicate_signatures_rejected(self):
        report, contract = evidence()
        contract["objects"][0]["signatures"].append("p_business_id uuid")
        with self.assertRaisesRegex(ValueError, "duplicate function signature"):
            tool.generate(report, contract, PROJECT)

    def test_wrong_project_refused(self):
        report, contract = evidence()
        with self.assertRaisesRegex(ValueError, "wrong Avenize project"):
            tool.generate(report, contract, "sbkgpisgkuhbalsxqkdr")

    def test_wrong_target_refused(self):
        report, contract = evidence()
        report["target"] = f"https://sbkgpisgkuhbalsxqkdr.supabase.co/?for={PROJECT}"
        with self.assertRaisesRegex(ValueError, "live verification target"):
            tool.generate(report, contract, PROJECT)

    def test_missing_summary_refused(self):
        report, contract = evidence()
        report["summary"]["missing"] = 18
        with self.assertRaisesRegex(ValueError, "count differs"):
            tool.generate(report, contract, PROJECT)

    def test_no_confirmed_missing_refused(self):
        report, contract = evidence()
        report["missing"] = []
        with self.assertRaisesRegex(ValueError, "no verified"):
            tool.generate(report, contract, PROJECT)

    def test_semicolon_in_name_rejected(self):
        report, contract = evidence()
        report["missing"][0]["name"] = "foo;DROP TABLE bar"
        with self.assertRaisesRegex(ValueError, "unsupported kind/name"):
            tool.generate(report, contract, PROJECT)

    def test_multiple_overloads_are_individually_checked(self):
        report, contract = evidence()
        contract["objects"][0]["signatures"].append("p_business_id uuid, p_mode text")
        sql = tool.generate(report, contract, PROJECT)
        self.assertIn("('function', 'feature_activation', 'p_business_id uuid, p_mode text')", sql)
        self.assertIn("count(*) AS expected_count", sql)

    def test_extraction_only_tables_still_generates_without_empty_values(self):
        report, contract = evidence()
        report["missing"] = [{"kind": "table", "name": "budget_allocations"}]
        report["summary"]["missing"] = 1
        sql = tool.generate(report, contract, PROJECT)
        self.assertIn("('table', 'budget_allocations', '')", sql)
        self.assertNotIn("JOIN (VALUES", sql)


if __name__ == "__main__":
    unittest.main()
