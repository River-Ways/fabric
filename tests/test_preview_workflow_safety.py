#!/usr/bin/env python3
"""Keep PR preview workflows secretless and their browser smoke server alive."""

from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
PR_BUILD_WORKFLOW = ROOT / ".github/workflows/cloudflare-pr-build.yml"
TRUSTED_PREVIEW_WORKFLOW = ROOT / ".github/workflows/cloudflare-preview.yml"
PERFORMANCE_WORKFLOW = ROOT / ".github/workflows/launch-performance.yml"
PRODUCTION_EVIDENCE_WORKFLOW = ROOT / ".github/workflows/production-evidence.yml"


class PreviewWorkflowSafetyTests(unittest.TestCase):
    def test_cloudflare_pr_verification_is_secretless_and_build_only(self):
        workflow = PR_BUILD_WORKFLOW.read_text(encoding="utf-8")
        lowered = workflow.lower()

        for forbidden in (
            "secrets.",
            "cloudflare_api_token",
            "cloudflare_account_id",
            "wrangler@4.133.0 deploy",
            "wrangler@4.133.0 delete",
            "pull-requests: write",
        ):
            self.assertNotIn(forbidden, lowered)

        self.assertIn("permissions:\n  contents: read", workflow)
        self.assertIn("persist-credentials: false", workflow)
        self.assertIn("Build-only PR verification (no credentials, no deployment)", workflow)
        self.assertIn("VITE_SUPABASE_URL: https://preview.invalid", workflow)
        self.assertIn("VITE_SUPABASE_ANON_KEY: preview-build-only-placeholder", workflow)
        self.assertIn("actions/upload-artifact@", workflow)

    def test_credentialed_preview_is_manual_and_restricted_to_the_integration_branch(self):
        workflow = TRUSTED_PREVIEW_WORKFLOW.read_text(encoding="utf-8")
        self.assertIn("workflow_dispatch:", workflow)
        self.assertNotIn("pull_request:", workflow)
        self.assertIn("if: github.ref == 'refs/heads/fix/certification-powershell-shell'", workflow)
        self.assertIn("verify:deploy-env", workflow)
        self.assertIn("verify:cloudflare-build", workflow)
        self.assertIn("CLOUDFLARE_API_TOKEN: ${{ secrets.CLOUDFLARE_API_TOKEN }}", workflow)


    def test_production_evidence_jobs_are_branch_restricted_and_do_not_persist_write_credentials(self):
        workflow = PRODUCTION_EVIDENCE_WORKFLOW.read_text(encoding="utf-8")
        trusted_ref = "github.ref == 'refs/heads/work/ads-gate-experience-acceleration-20261128'"

        self.assertIn("workflow_dispatch:", workflow)
        self.assertNotIn("push:", workflow)
        self.assertIn(f"if: inputs.run_cloudflare && {trusted_ref}", workflow)
        self.assertIn(f"if: {trusted_ref}", workflow)
        self.assertIn(f"if: inputs.run_auth && {trusted_ref}", workflow)
        self.assertIn(f"if: inputs.run_payment && {trusted_ref}", workflow)
        telemetry = workflow.split("  telemetry:", 1)[1].split("  record-evidence:", 1)[0]
        recorder = workflow.split("  record-evidence:", 1)[1].split("  auth:", 1)[0]
        self.assertIn("persist-credentials: false", telemetry)
        self.assertNotIn("contents: write", telemetry)
        self.assertIn("needs: telemetry", recorder)
        self.assertIn("needs.telemetry.result == 'success'", recorder)
        self.assertIn("permissions:\\n      contents: write", recorder)
        self.assertIn("GH_TOKEN: ${{ github.token }}", recorder)
        self.assertIn('git -c http.extraheader="AUTHORIZATION: basic', recorder)

    def test_performance_builds_use_nonproduction_supabase_values(self):
        workflow = PERFORMANCE_WORKFLOW.read_text(encoding="utf-8")
        build = workflow.split("- name: Production build", 1)[1].split(
            "- name: Build flamegraph", 1
        )[0]
        flamegraph = workflow.split("- name: Build flamegraph", 1)[1].split(
            "- name: Marketing and Lighthouse smoke", 1
        )[0]
        for section in (build, flamegraph):
            self.assertIn("VITE_SUPABASE_URL: https://preview.invalid", section)
            self.assertIn("VITE_SUPABASE_ANON_KEY: preview-build-only-placeholder", section)
        self.assertNotIn("secrets.", workflow.lower())

    def test_browser_and_lighthouse_smokes_share_the_preview_server_lifetime(self):
        workflow = PERFORMANCE_WORKFLOW.read_text(encoding="utf-8")
        smoke = workflow.split("- name: Marketing and Lighthouse smoke", 1)[1].split(
            "- name: Upload performance artifacts", 1
        )[0]
        for required in (
            "vite preview --host 127.0.0.1 --port 4173 --strictPort",
            "server_pid=$!",
            "trap cleanup EXIT",
            "node scripts/marketing-smoke.mjs",
            "npx lhci collect",
        ):
            self.assertIn(required, smoke)


if __name__ == "__main__":
    unittest.main(verbosity=2)
