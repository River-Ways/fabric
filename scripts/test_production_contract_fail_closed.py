#!/usr/bin/env python3
"""Regression tests for fail-closed production certification paths."""
import importlib.util
import subprocess
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parent.parent
MODULE_PATH = ROOT / "scripts" / "verify_production_contract.py"
SPEC = importlib.util.spec_from_file_location("verify_production_contract", MODULE_PATH)
verifier = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
SPEC.loader.exec_module(verifier)


class RpcStatusFailClosedTests(unittest.TestCase):
    def probe(self, code, body):
        with patch.object(verifier, "request", return_value=(code, body)), \
             patch.object(verifier, "openapi_has_rpc", return_value=None):
            return verifier.rpc_status(
                "https://example.invalid", "sensitive_rpc", "test-key",
                ["p_business_id uuid"],
            )

    def test_401_is_unknown_not_present(self):
        self.assertEqual(self.probe(401, '{"message":"Unauthorized"}'), (None, None))

    def test_403_is_unknown_not_present(self):
        self.assertEqual(self.probe(403, '{"message":"Forbidden"}'), (None, None))

    def test_application_validation_error_can_confirm_resolution(self):
        self.assertEqual(self.probe(400, '{"message":"invalid business state"}'), (True, None))

    def test_explicit_not_found_remains_absent(self):
        self.assertEqual(self.probe(404, '{"message":"not found"}'), (False, None))


class LegacyRunnerRetirementTests(unittest.TestCase):
    def test_legacy_live_runner_exits_nonzero_without_applying(self):
        result = subprocess.run(
            ["bash", str(ROOT / "scripts" / "apply_migrations_live.sh")],
            cwd=ROOT, text=True, capture_output=True, check=False,
        )
        self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
        self.assertIn("retired", result.stderr.lower())
        self.assertIn("will not apply migrations", result.stderr.lower())

    def test_edge_deploy_pipeline_preserves_cli_failure(self):
        source = (ROOT / "scripts" / "deploy_edge_functions.sh").read_text()
        self.assertIn("set -o pipefail", source)
        self.assertIn('supabase functions deploy "$fn"', source)


if __name__ == "__main__":
    unittest.main(verbosity=2)
