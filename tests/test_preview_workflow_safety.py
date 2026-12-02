#!/usr/bin/env python3
"""Keep PR builds secretless and credentialed previews owner-controlled."""

from pathlib import Path
import json
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
PR_WORKFLOW = ROOT / ".github/workflows/cloudflare-preview.yml"
TRUSTED_WORKFLOW = ROOT / ".github/workflows/cloudflare-trusted-preview.yml"
PERFORMANCE_WORKFLOW = ROOT / ".github/workflows/launch-performance.yml"
CI_WORKFLOW = ROOT / ".github/workflows/ci.yml"
MOBILE_NATIVE_WORKFLOW = ROOT / ".github/workflows/mobile-native-build.yml"
UX_WORKFLOW = ROOT / ".github/workflows/ux-tests.yml"
SCHEMA_DRIFT_WORKFLOW = ROOT / ".github/workflows/schema-drift.yml"
STORE_READINESS_WORKFLOW = ROOT / ".github/workflows/store-readiness.yml"
MOBILE_TRUSTED_WORKFLOW = ROOT / ".github/workflows/mobile-native-trusted-build.yml"
WRANGLER_CONFIG = ROOT / "wrangler.jsonc"
WORKFLOW_DIR = ROOT / ".github/workflows"


def extract_job_blocks(workflow: str) -> dict[str, str]:
    """Return top-level GitHub Actions job blocks without a YAML dependency."""
    lines = workflow.splitlines()
    jobs_index = lines.index("jobs:")
    starts = []
    for index in range(jobs_index + 1, len(lines)):
        line = lines[index]
        if line and not line.startswith(" "):
            break
        match = re.fullmatch(r"  ([A-Za-z0-9_-]+):", line)
        if match:
            starts.append((index, match.group(1)))

    blocks = {}
    for offset, (start, name) in enumerate(starts):
        end = starts[offset + 1][0] if offset + 1 < len(starts) else len(lines)
        blocks[name] = "\n".join(lines[start:end])
    return blocks


class PreviewWorkflowSafetyTests(unittest.TestCase):
    def test_untrusted_pr_build_has_no_credentials_or_deploy_capability(self):
        workflow = PR_WORKFLOW.read_text(encoding="utf-8")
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

    def test_credentialed_preview_is_manual_and_main_only(self):
        workflow = TRUSTED_WORKFLOW.read_text(encoding="utf-8")
        trigger_section = workflow.split("permissions:", 1)[0]
        self.assertIn("workflow_dispatch:", trigger_section)
        for forbidden in ("pull_request:", "pull_request_target:", "push:", "workflow_run:"):
            self.assertNotIn(forbidden, trigger_section)

        jobs = extract_job_blocks(workflow)
        self.assertTrue({"preview", "cleanup"}.issubset(jobs))
        for name, block in jobs.items():
            with self.subTest(job=name):
                self.assertRegex(block, r"(?m)^    if: github\.ref == 'refs/heads/main' && inputs\.operation == '(?:deploy|cleanup)'$")
                self.assertIn("ref: ${{ github.sha }}", block)
                self.assertIn("persist-credentials: false", block)

        for name, deploy_step in (
            ("preview", "- name: Deploy Cloudflare preview"),
            ("cleanup", "- name: Delete Cloudflare preview worker"),
        ):
            block = jobs[name]
            self.assertIn(deploy_step, block)
            self.assertEqual(block.count("CLOUDFLARE_API_TOKEN: ${{ secrets.CLOUDFLARE_API_TOKEN }}"), 1)
            self.assertEqual(block.count("CLOUDFLARE_ACCOUNT_ID: ${{ secrets.CLOUDFLARE_ACCOUNT_ID }}"), 1)
            self.assertLess(block.index(deploy_step), block.index("CLOUDFLARE_API_TOKEN"))
            self.assertLess(block.index(deploy_step), block.index("CLOUDFLARE_ACCOUNT_ID"))

        self.assertNotIn("github.event.pull_request", workflow)
        self.assertNotIn("inputs.ref", workflow)
        self.assertNotIn("inputs.branch", workflow)
        self.assertIn("verify:deploy-env", workflow)
        self.assertIn("verify:cloudflare-build", workflow)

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

    def test_canonical_ci_does_not_expose_unused_supabase_test_secrets(self):
        workflow = CI_WORKFLOW.read_text(encoding="utf-8")
        for credential_name in ("SUPABASE_TEST_URL", "SUPABASE_TEST_KEY"):
            with self.subTest(credential=credential_name):
                self.assertNotIn(credential_name, workflow)


    def test_additional_pr_workflows_are_read_only_and_do_not_persist_tokens(self):
        expected_checkout_counts = {
            PERFORMANCE_WORKFLOW: 1,
            MOBILE_NATIVE_WORKFLOW: 2,
            UX_WORKFLOW: 3,
            SCHEMA_DRIFT_WORKFLOW: 8,
            STORE_READINESS_WORKFLOW: 1,
        }
        for path, expected_checkouts in expected_checkout_counts.items():
            with self.subTest(workflow=path.name):
                workflow = path.read_text(encoding="utf-8")
                self.assertIn("pull_request:", workflow)
                self.assertRegex(workflow, r"(?m)^permissions:\n  contents: read$")
                self.assertEqual(workflow.count("actions/checkout@"), expected_checkouts)
                self.assertEqual(workflow.count("persist-credentials: false"), expected_checkouts)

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


    def test_every_pull_request_workflow_discards_checkout_credentials(self):
        def checkout_blocks(workflow: str):
            lines = workflow.splitlines()
            blocks = []
            for index, line in enumerate(lines):
                if "actions/checkout@" not in line:
                    continue
                if re.match(r"^\s*-\s+uses:\s*actions/checkout@", line):
                    step_indent = len(line) - len(line.lstrip())
                    start = index
                else:
                    use_indent = len(line) - len(line.lstrip())
                    step_indent = max(0, use_indent - 2)
                    start = index
                    for previous in range(index - 1, -1, -1):
                        candidate = lines[previous]
                        if candidate.strip() and len(candidate) - len(candidate.lstrip()) == step_indent and candidate.lstrip().startswith("- "):
                            start = previous
                            break
                end = index + 1
                while end < len(lines):
                    candidate = lines[end]
                    if candidate.strip():
                        indent = len(candidate) - len(candidate.lstrip())
                        if indent <= step_indent and candidate.lstrip().startswith("- "):
                            break
                        if indent < step_indent:
                            break
                    end += 1
                blocks.append("\n".join(lines[start:end]))
            return blocks

        checked = []
        for path in sorted(WORKFLOW_DIR.glob("*.yml")):
            workflow = path.read_text(encoding="utf-8")
            if not re.search(r"(?m)^  pull_request(?:_target)?:", workflow):
                continue
            self.assertIn("contents: read", workflow)
            self.assertNotIn("secrets.", workflow.lower())
            self.assertNotIn("pull_request_target:", workflow)
            self.assertNotIn("persist-credentials: true", workflow)
            self.assertNotRegex(workflow, r"(?m)^\s+(?:contents|pull-requests|actions|checks|deployments|id-token):\s*write\s*$")
            blocks = checkout_blocks(workflow)
            checked.append((path.name, len(blocks)))
            for index, block in enumerate(blocks):
                with self.subTest(workflow=path.name, checkout=index):
                    self.assertIn("persist-credentials: false", block)
        self.assertTrue(checked, "Expected to inspect at least one pull-request workflow")

    def test_mobile_pr_build_is_secretless_and_trusted_build_is_main_only(self):
        pr = MOBILE_NATIVE_WORKFLOW.read_text(encoding="utf-8")
        trusted = MOBILE_TRUSTED_WORKFLOW.read_text(encoding="utf-8")
        pr_triggers = pr.split("permissions:", 1)[0]
        trusted_triggers = trusted.split("permissions:", 1)[0]
        self.assertIn("pull_request:", pr_triggers)
        self.assertNotIn("secrets.", pr.lower())
        self.assertIn("VITE_SUPABASE_URL: https://preview.invalid", pr)
        self.assertIn("VITE_SUPABASE_ANON_KEY: preview-build-only-placeholder", pr)
        self.assertNotIn("pull_request:", trusted_triggers)
        self.assertIn("workflow_dispatch:", trusted_triggers)
        self.assertIn("branches: [main]", trusted_triggers)
        self.assertEqual(trusted.count("if: github.ref == 'refs/heads/main'"), 2)
        self.assertIn("secrets.VITE_SUPABASE_URL", trusted)
        self.assertIn("secrets.VITE_SUPABASE_ANON_KEY", trusted)
        self.assertNotIn("wrangler", trusted.lower())
        self.assertNotIn("paystack", trusted.lower())

    def test_cloudflare_worker_preview_configuration_is_explicit(self):
        config = json.loads(WRANGLER_CONFIG.read_text(encoding="utf-8"))
        self.assertEqual(config.get("previews"), {})


if __name__ == "__main__":
    unittest.main(verbosity=2)
