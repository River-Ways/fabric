import subprocess
import unittest
from unittest.mock import patch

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


if __name__ == "__main__":
    unittest.main()
