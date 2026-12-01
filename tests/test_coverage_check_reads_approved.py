"""The coverage check must read the set that is APPLIED, not planner output.

THE DEFECT THIS PINS
--------------------
`check_reviewed_set_table_coverage.py` defaulted to `convergence_plan.json` —
planner output. The set that is actually applied comes from
`convergence_plan.approved.json` (`apply_convergence_plan.sh` ->
`validate_convergence_plan.py`). Planner output is inert until a separate
approval pins it, and a migration can be APPROVED without appearing in the
plan.

That divergence is not hypothetical: the review process itself widens the
approved set (`reviewed_apply_set` 31 -> 32 when the CL-53 repair was
registered). Any migration added to the approval but not to the planner is
applied to production while never being coverage-checked — which is precisely
the `security_audit_log` failure the check exists to catch.

WHY THE EXISTING TEST DID NOT CATCH IT
--------------------------------------
`CoverageCheckIsWired` asserts exit 0 on the real repo. With the committed plan
and the committed approval holding IDENTICAL sets, both inputs produce the same
verdict, so a wrong-input bug is invisible. The test proved the script runs, not
that it reads the right file.

The fix is pinned in three parts:
  1. a deliberately divergent pair of documents (the case that discriminates);
  2. the default must be the approved snapshot;
  3. an absent approved snapshot must be INCONCLUSIVE, never a silent fallback
     to planner output.
"""
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIG = ROOT / "supabase" / "migrations"
SCRIPT = ROOT / "scripts" / "check_reviewed_set_table_coverage.py"
APPROVED = ROOT / "supabase" / "contract" / "convergence_plan.approved.json"
PLAN = ROOT / "supabase" / "contract" / "convergence_plan.json"

# A migration whose SQL-language body reads a table it does not create and that
# is not in PRESENT_EXTERNALLY, so the checker must reject a set containing it
# alone. `is_business_in_trial()` reads `business_entitlements`.
UNSAFE_ALONE = "049_server_side_trial.sql"

# A migration with no SQL-language body, so it never triggers the check.
SAFE = "zzzb_security_audit_log_bootstrap.sql"


def run_check(*args: str, env: dict | None = None) -> subprocess.CompletedProcess:
    return subprocess.run(
        [sys.executable, str(SCRIPT), *args],
        capture_output=True, text=True, cwd=ROOT, env=env,
    )


class DivergentPlansAreDiscriminated(unittest.TestCase):
    """The discriminating case: approved widens beyond the plan."""

    def setUp(self):
        for name in (UNSAFE_ALONE, SAFE):
            self.assertTrue(
                (MIG / name).exists(),
                f"fixture migration {name} is required for this test",
            )
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.dir = Path(self.tmp.name)

    def _write(self, name: str, files: list[str]) -> Path:
        p = self.dir / name
        p.write_text(json.dumps({"reviewed_apply_set": files}))
        return p

    def test_unsafe_migration_alone_is_rejected(self):
        """Positive control: the fixture really is unsafe on its own."""
        p = self._write("approved.json", [UNSAFE_ALONE])
        r = run_check("--plan", str(p))
        self.assertEqual(
            r.returncode, 1,
            "the fixture must be rejected when checked alone, or this test "
            "cannot discriminate:\n" + r.stdout + r.stderr,
        )

    def test_approved_wider_than_plan_is_caught(self):
        """The defect: approved contains what the plan does not.

        Reading the plan -> 0 (blind). Reading the approval -> 1 (correct).
        """
        plan = self._write("plan.json", [SAFE])
        approved = self._write("approved.json", [SAFE, UNSAFE_ALONE])

        plan_rc = run_check("--plan", str(plan)).returncode
        approved_rc = run_check("--plan", str(approved)).returncode

        self.assertEqual(plan_rc, 0, "the plan alone is the safe set")
        self.assertEqual(
            approved_rc, 1,
            "checking the approved snapshot must reject the unsafe migration "
            "the plan omits",
        )
        self.assertNotEqual(
            plan_rc, approved_rc,
            "the two inputs must diverge, or the wrong-input bug is invisible",
        )

    def test_approved_narrower_than_plan_is_caught(self):
        """The mirror case: the plan proposes what was never approved.

        An unapproved migration must not be silently blessed by a check that
        happens to read the plan.
        """
        plan = self._write("plan.json", [SAFE, UNSAFE_ALONE])
        approved = self._write("approved.json", [SAFE])

        self.assertEqual(run_check("--plan", str(plan)).returncode, 1)
        self.assertEqual(run_check("--plan", str(approved)).returncode, 0)


class DefaultInputIsTheApprovedSnapshot(unittest.TestCase):
    """The default must be the applied set, not planner output."""

    def test_default_reads_the_approved_snapshot(self):
        r = run_check()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn(
            "convergence_plan.approved.json", r.stdout,
            "the default input must be the approved snapshot; planner output "
            "would pass a set the apply path rejects",
        )
        self.assertNotIn(
            "(from convergence_plan.json)", r.stdout,
            "the default must not read planner output",
        )

    def test_source_names_the_approved_document(self):
        src = SCRIPT.read_text()
        self.assertIn("convergence_plan.approved.json", src)
        self.assertNotIn(
            'PLAN = ROOT / "supabase" / "contract" / "convergence_plan.json"',
            src,
            "a module-level PLAN pointing at planner output is the defect",
        )

    def test_real_repo_plan_and_approval_agree_today(self):
        """Records the current state, so a future divergence is visible.

        Not a correctness claim about the sets - only that today they match,
        which is why the wrong-input bug produced no symptom.
        """
        plan = json.loads(PLAN.read_text())["reviewed_apply_set"]
        approved = json.loads(APPROVED.read_text())["reviewed_apply_set"]
        self.assertEqual(
            plan, approved,
            "plan and approved have diverged - re-run the coverage check "
            "against the approval and review the difference",
        )


class AbsentApprovalIsInconclusive(unittest.TestCase):
    """No approval means INCONCLUSIVE, never a silent fallback."""

    def test_absent_approved_snapshot_refuses(self):
        with tempfile.TemporaryDirectory() as tmp:
            missing = Path(tmp) / "nope.json"
            r = run_check("--plan", str(missing))
        self.assertEqual(
            r.returncode, 2,
            "an absent approved snapshot must be INCONCLUSIVE (2), not pass:\n"
            + r.stdout + r.stderr,
        )
        self.assertIn("INCONCLUSIVE", r.stdout)

    def test_malformed_approved_snapshot_refuses(self):
        with tempfile.TemporaryDirectory() as tmp:
            bad = Path(tmp) / "approved.json"
            bad.write_text(json.dumps({"reviewed_apply_set": "not-a-list"}))
            r = run_check("--plan", str(bad))
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertIn("INCONCLUSIVE", r.stdout)

    def test_env_override_is_honoured(self):
        """APPROVED_FILE must match the apply path's own override."""
        import os
        env = dict(os.environ)
        env["APPROVED_FILE"] = "/tmp/definitely-absent-approval.json"
        r = run_check(env=env)
        self.assertEqual(
            r.returncode, 2,
            "APPROVED_FILE must be honoured, or the check reads a different "
            "document than the apply path:\n" + r.stdout + r.stderr,
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
