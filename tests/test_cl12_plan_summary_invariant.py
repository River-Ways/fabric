"""Ensure a SHA-pinned reviewed set cannot carry a contradictory count.

This test is offline, uses throwaway JSON manifests, and never calls Supabase.
The source branch starts from PR #610, which currently has 31 files but
summary.reviewed_apply_migrations=30; this must fail closed until reapproved.
"""
from __future__ import annotations

import hashlib
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
sys.path.insert(0, str(ROOT / "tests"))
from validate_convergence_plan import SECURITY_REPAIR_MIGRATIONS  # noqa: E402
from _provenance_fixture import build_bound_approval  # noqa: E402


class PlanSummaryInvariant(unittest.TestCase):
    def run_gate(self, *, plan_count=None, approval_count=None,
                 malformed=None):
        filenames = sorted(set(SECURITY_REPAIR_MIGRATIONS))
        hashes = {m: hashlib.sha256((ROOT / "supabase" / "migrations" / m).read_bytes()).hexdigest()
                  for m in filenames}
        plan = {"reviewed_apply_set": filenames}
        approval = {"reviewed_apply_set": filenames, "migration_sha256": hashes}
        if plan_count is not None:
            plan["summary"] = {"reviewed_apply_migrations": plan_count}
        if approval_count is not None:
            approval["summary"] = {"reviewed_apply_migrations": approval_count}
        if malformed == "plan":
            plan["summary"] = {"reviewed_apply_migrations": str(len(filenames))}
        if malformed == "approval":
            approval["summary"] = {"reviewed_apply_migrations": True}
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            plan_path = tmp_path / "plan.json"
            approval_path = tmp_path / "approved.json"
            # Approval is bound to the evidence that produced the set (issue
            # #614). The summary-invariant tests exercise a guard that fires
            # BEFORE provenance, so the binding does not change their outcome --
            # but the tests that expect rc=0 need a genuinely bound record.
            bound, bound_env = build_bound_approval(tmp_path, filenames)
            approval.update(bound)
            plan_path.write_text(json.dumps(plan), encoding="utf-8")
            approval_path.write_text(json.dumps(approval), encoding="utf-8")
            env = dict(os.environ, REPO_ROOT=str(ROOT),
                       PLAN_FILE=str(plan_path), APPROVED_FILE=str(approval_path))
            env.update(bound_env)
            return subprocess.run(
                [sys.executable, str(ROOT / "scripts" / "validate_convergence_plan.py"), "--quiet"],
                capture_output=True, text=True, env=env, cwd=ROOT, timeout=30
            )

    def test_matching_summaries_pass(self):
        count = len(SECURITY_REPAIR_MIGRATIONS)
        r = self.run_gate(plan_count=count, approval_count=count)
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_plan_summary_30_for_31_is_rejected(self):
        count = len(SECURITY_REPAIR_MIGRATIONS)
        r = self.run_gate(plan_count=count - 1, approval_count=count)
        self.assertEqual(r.returncode, 12, r.stderr)
        self.assertIn("summary.reviewed_apply_migrations", r.stderr)

    def test_approval_summary_stale_is_rejected(self):
        count = len(SECURITY_REPAIR_MIGRATIONS)
        r = self.run_gate(plan_count=count, approval_count=count - 1)
        self.assertEqual(r.returncode, 12, r.stderr)

    def test_both_summaries_matching_each_other_but_wrong_are_rejected(self):
        count = len(SECURITY_REPAIR_MIGRATIONS)
        r = self.run_gate(plan_count=count - 1, approval_count=count - 1)
        self.assertEqual(r.returncode, 12, r.stderr)

    def test_boolean_is_not_an_integer_summary(self):
        count = len(SECURITY_REPAIR_MIGRATIONS)
        r = self.run_gate(plan_count=count, approval_count=count, malformed="approval")
        self.assertEqual(r.returncode, 12, r.stderr)

    def test_string_summary_is_rejected(self):
        count = len(SECURITY_REPAIR_MIGRATIONS)
        r = self.run_gate(plan_count=count, approval_count=count, malformed="plan")
        self.assertEqual(r.returncode, 12, r.stderr)

    def test_legacy_minimal_fixture_without_summary_still_supported(self):
        r = self.run_gate()
        self.assertEqual(r.returncode, 0, r.stderr)


if __name__ == "__main__":
    unittest.main()
