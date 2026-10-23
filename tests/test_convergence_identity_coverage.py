"""Source-only adversarial controls for confirmed-MISSING identity coverage."""
from __future__ import annotations

import importlib.util
import unittest
from pathlib import Path

F = Path(__file__).resolve().parents[1] / "scripts/check_convergence_identity_coverage.py"
spec = importlib.util.spec_from_file_location("cl12_identity_gate", F)
assert spec is not None and spec.loader is not None
tool = importlib.util.module_from_spec(spec)
spec.loader.exec_module(tool)

PROJECT = "kgsgqvatyleetyquffya"
COMMIT = "a363287574c45beaeae7f923ddb9fae15310acdb"
SUM = "ab" * 32


def make(missing_count=100, covered_count=100, unknown_count=109):
    missing = [
        {"kind": ("table" if i % 2 else "function"), "name": f"required_{i:03}"}
        for i in range(missing_count)
    ]
    report = {
        "target": f"https://{PROJECT}.supabase.co",
        "summary": {"missing": missing_count, "unknown": unknown_count},
        "missing": missing,
        "unknown": [
            {"kind": "function" if i < 99 else "bucket", "name": f"unknown_{i:03}"}
            for i in range(unknown_count)
        ],
    }
    plan = {"reviewed_apply_set": ["a.sql", "b.sql"],
            "summary": {"reviewed_apply_migrations": 2}}
    defs = {
        "project_ref": PROJECT, "source_commit": COMMIT,
        "verification_sha256": SUM, "plan_sha256": SUM,
        "definitions": [
            {"kind": row["kind"], "name": row["name"],
             "migration": "a.sql" if i % 2 else "b.sql"}
            for i, row in enumerate(missing[:covered_count])
        ],
    }
    return report, plan, defs


def result(report, plan, defs):
    return tool.validate(
        report, plan, defs,
        project_ref=PROJECT, source_commit=COMMIT,
        report_sha256=SUM, plan_sha256=SUM
    )


class IdentityCoverageGate(unittest.TestCase):
    def test_58_file_equivalent_100_of_100(self):
        r, p, d = make()
        errors, metrics = result(r, p, d)
        self.assertEqual(errors, [])
        self.assertEqual(metrics["identity_covered"], 100)
        self.assertEqual(metrics["unreachable_not_counted_missing"], 109)

    def test_30_file_equivalent_20_of_100_refused(self):
        r, p, d = make(covered_count=20)
        errors, metrics = result(r, p, d)
        self.assertEqual(metrics["identity_uncovered"], 80)
        self.assertTrue(any("80 / 100" in e for e in errors))

    def test_missing_bucket_is_unknown_not_added_to_requirement(self):
        r, p, d = make()
        self.assertEqual(result(r, p, d)[1]["confirmed_missing"], 100)
        self.assertEqual(r["unknown"][-1]["kind"], "bucket")

    def test_same_name_different_kind_does_not_count(self):
        r, p, d = make()
        d["definitions"][0]["kind"] = "table"  # first missing is function
        self.assertEqual(result(r, p, d)[1]["identity_uncovered"], 1)

    def test_wrong_source_commit_refused(self):
        r, p, d = make()
        d["source_commit"] = "f" * 40
        self.assertTrue(any("source_commit" in e for e in result(r, p, d)[0]))

    def test_wrong_plan_hash_refused(self):
        r, p, d = make()
        d["plan_sha256"] = "0" * 64
        self.assertTrue(any("another proposed plan" in e for e in result(r, p, d)[0]))

    def test_wrong_project_refused(self):
        r, p, d = make()
        d["project_ref"] = "sbkgpisgkuhbalsxqkdr"
        self.assertTrue(result(r, p, d)[0])

    def test_unknown_cannot_be_counted_missing_at_same_time(self):
        r, p, d = make()
        r["unknown"].append(r["missing"][0])
        r["summary"]["unknown"] += 1
        self.assertTrue(any("simultaneously" in e for e in result(r, p, d)[0]))

    def test_report_stale_summary_refused(self):
        r, p, d = make()
        r["summary"]["missing"] = 18
        self.assertTrue(any("summary differs" in e for e in result(r, p, d)[0]))

    def test_unrecognized_identity_refused(self):
        r, p, d = make()
        r["missing"][0]["kind"] = "bucket"
        self.assertTrue(any("bad kind" in e for e in result(r, p, d)[0]))

    def test_unmapped_identity_refused(self):
        r, p, d = make()
        d["definitions"].pop()
        self.assertEqual(result(r, p, d)[1]["identity_uncovered"], 1)

    def test_not_selected_migration_does_not_cover(self):
        r, p, d = make()
        d["definitions"][0]["migration"] = "not_reviewed.sql"
        self.assertEqual(result(r, p, d)[1]["identity_uncovered"], 1)


if __name__ == "__main__":
    unittest.main()
