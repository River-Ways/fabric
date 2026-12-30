import contextlib
import io
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

from scripts import avenize_control_plane


class ControlPlaneCheckStatusTests(unittest.TestCase):
    def _run_with_exit_code(self, exit_code, *, required=True):
        completed = subprocess.CompletedProcess(
            args=["synthetic-check"],
            returncode=exit_code,
            stdout="check output",
            stderr="",
        )
        with patch.object(avenize_control_plane.subprocess, "run", return_value=completed):
            return avenize_control_plane.run(
                "synthetic-check",
                ["synthetic-check"],
                required=required,
            )

    def _run_main(self, env):
        with tempfile.TemporaryDirectory() as directory:
            report_path = Path(directory) / "control-plane.json"
            fake_run = Mock(
                side_effect=lambda name, command, **kwargs: {
                    "name": name,
                    "status": "PASS",
                    "exit_code": 0,
                    "duration_seconds": 0,
                    "output_tail": "synthetic pass",
                }
            )
            with patch.dict(os.environ, env, clear=True):
                with patch.object(avenize_control_plane, "REPORT", report_path):
                    with patch.object(avenize_control_plane, "run", fake_run):
                        with contextlib.redirect_stdout(io.StringIO()):
                            code = avenize_control_plane.main()
            report = json.loads(report_path.read_text(encoding="utf-8"))
            return code, report, fake_run

    def test_zero_exit_is_pass(self):
        self.assertEqual(self._run_with_exit_code(0)["status"], "PASS")

    def test_exit_two_is_blocked_not_failed(self):
        result = self._run_with_exit_code(2)
        self.assertEqual(result["status"], "BLOCKED")
        self.assertEqual(result["exit_code"], 2)

    def test_other_required_nonzero_exit_is_fail(self):
        self.assertEqual(self._run_with_exit_code(1)["status"], "FAIL")

    def test_other_optional_nonzero_exit_is_warning(self):
        self.assertEqual(self._run_with_exit_code(1, required=False)["status"], "WARN")

    def test_workflow_requires_manual_production_opt_ins(self):
        workflow_path = (
            Path(__file__).resolve().parents[2]
            / ".github"
            / "workflows"
            / "avenize-control-plane.yml"
        )
        workflow = workflow_path.read_text(encoding="utf-8")
        self.assertIn("run_production_certification:", workflow)
        self.assertIn("run_production_e2e:", workflow)
        self.assertGreaterEqual(workflow.count("default: false"), 2)
        self.assertIn(
            "github.event_name == 'workflow_dispatch' && inputs.run_production_certification",
            workflow,
        )
        self.assertIn(
            "github.event_name == 'workflow_dispatch' && inputs.run_production_e2e",
            workflow,
        )
        self.assertNotIn("vercel env pull", workflow)

    def test_production_mutations_are_blocked_without_explicit_opt_in(self):
        code, report, fake_run = self._run_main({
            "AVENIZE_ENABLE_PRODUCTION_CERTIFICATION": "false",
            "AVENIZE_ENABLE_PRODUCTION_E2E": "false",
        })
        called = [call.args[0] for call in fake_run.call_args_list]
        self.assertEqual(code, 2)
        self.assertNotIn("production-certification", called)
        self.assertNotIn("production-e2e", called)
        self.assertIn("production-certification", report["blocked_checks"])
        self.assertIn("production-e2e", report["blocked_checks"])

    def test_production_checks_require_both_explicit_opt_ins_and_credentials(self):
        code, report, fake_run = self._run_main({
            "AVENIZE_ENABLE_PRODUCTION_CERTIFICATION": "true",
            "AVENIZE_ENABLE_PRODUCTION_E2E": "true",
            "SUPABASE_URL": "https://example.invalid",
            "SUPABASE_KEY": "public-test-key",
            "SUPABASE_SERVICE_ROLE_KEY": "synthetic-service-role",
            "APP_URL": "https://app.example.invalid",
        })
        called = [call.args[0] for call in fake_run.call_args_list]
        self.assertEqual(code, 0)
        self.assertIn("production-certification", called)
        self.assertIn("production-e2e", called)
        self.assertNotIn("production-certification", report["blocked_checks"])
        self.assertNotIn("production-e2e", report["blocked_checks"])


if __name__ == "__main__":
    unittest.main()
