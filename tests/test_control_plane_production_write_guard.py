#!/usr/bin/env python3
"""Fail-closed regression tests for Avenize production write boundaries."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]


def read(path: str) -> str:
    return (ROOT / path).read_text(encoding="utf-8")


class ProductionWriteBoundaryTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.workflow = read(".github/workflows/avenize-control-plane.yml")
        cls.ci = read(".github/workflows/ci.yml")
        cls.control = read("scripts/avenize_control_plane.py")
        cls.e2e = read("scripts/e2e-production.sh")
        cls.cert = read("scripts/governance/production_certification.py")

    def test_manual_production_input_defaults_false(self):
        self.assertIn("allow_production_mutations:", self.workflow)
        self.assertIn("default: false", self.workflow)

    def test_local_job_has_no_production_secrets_or_vercel(self):
        local = self.workflow.split("  production-verification:", 1)[0]
        self.assertIn("ALLOW_PRODUCTION_MUTATIONS: '0'", local)
        self.assertNotIn("secrets.SUPABASE_SERVICE_ROLE_KEY", local)
        self.assertNotIn("E2E_EMAIL", local)
        self.assertNotIn("E2E_PASSWORD", local)
        self.assertNotIn("VERCEL", self.workflow)

    def test_production_job_is_main_manual_and_double_gated(self):
        production = self.workflow.split("  production-verification:", 1)[1]
        condition = production.split("\n    environment:", 1)[0]
        for required in (
            "github.event_name == 'workflow_dispatch'",
            "github.ref == 'refs/heads/main'",
            "inputs.allow_production_mutations == true",
            "vars.PRODUCTION_VERIFICATION_ENABLED == 'true'",
            "needs.control-plane.result == 'success'",
        ):
            self.assertIn(required, condition)
        self.assertIn("environment: production-verification", production)

    def test_service_role_is_scoped_only_to_manual_production_steps(self):
        self.assertEqual(self.workflow.count("secrets.SUPABASE_SERVICE_ROLE_KEY"), 3)
        self.assertNotIn("E2E_EMAIL", self.workflow)
        self.assertNotIn("E2E_PASSWORD", self.workflow)

    def test_ci_does_not_inject_unused_supabase_test_secrets_globally(self):
        self.assertNotIn("SUPABASE_TEST_URL", self.ci)
        self.assertNotIn("SUPABASE_TEST_KEY", self.ci)
        self.assertIn("test_control_plane_production_write_guard.py", self.ci)

    def test_control_plane_local_only_never_runs_live_probes(self):
        self.assertIn('local_only = "--local-only" in sys.argv[1:]', self.control)
        self.assertIn('os.environ.get("ALLOW_PRODUCTION_MUTATIONS") == "1" and not local_only', self.control)
        self.assertIn("if blocked and not local_only", self.control)
        self.assertIn('"execution_mode": "LOCAL_ONLY" if local_only', self.control)

    def test_e2e_guard_precedes_network_and_rejects_persistent_accounts(self):
        guard = self.e2e.index('if [[ "${ALLOW_PRODUCTION_MUTATIONS:-}" != "1" ]]')
        first_curl = self.e2e.index("curl ")
        self.assertLess(guard, first_curl)
        self.assertIn('if [[ -n "${E2E_EMAIL:-}" || -n "${E2E_PASSWORD:-}" ]]', self.e2e)
        self.assertIn('if [ -n "$DISPOSABLE_USER" ] && [ -n "$BUSINESS_ID" &&', self.e2e.replace(' ] && [ -n "$SERVICE_KEY" ]; then', ' &&'))

    def test_live_checkout_post_is_withheld(self):
        self.assertNotIn('curl -sS -o /dev/null -w \'%{http_code}\' -X POST "$BASE/functions/v1/subscription-checkout"', self.e2e)
        self.assertIn("live checkout POST withheld", self.e2e)

    def test_production_certification_requires_owner_gate_and_disposable_credentials(self):
        guard = self.cert.index('if os.environ.get("ALLOW_PRODUCTION_MUTATIONS") != "1":')
        self.assertLess(guard, self.cert.index("base, key = self_calibrate()"))
        self.assertIn('if not SERVICE_KEY:', self.cert)
        self.assertIn("if E2E_EMAIL or E2E_PASSWORD:", self.cert)


if __name__ == "__main__":
    unittest.main(verbosity=2)
