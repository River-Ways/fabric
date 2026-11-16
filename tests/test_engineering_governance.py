"""Regression tests for the repository-level engineering change-control gate."""
from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts" / "governance"))

import checks  # noqa: E402
import avenize_governance  # noqa: E402


FIXTURES = {
    "governance/AVENIZE-ENGINEERING-EXCELLENCE-STANDARD.md": (
        "## 5. Customer Experience Protection Contract\n"
        "## 7. Security and privacy assurance\n"
        "## 14. Release stop conditions\n"
    ),
    "governance/AVENIZE-ENGINEERING-IMPLEMENTATION-REGISTER.md": "GOV-06\n",
    "governance/enforcement-registry.json": (
        '{"rules":[{"rule_id":"engineering.change.contract","layer":"governing",'
        '"severity":"P0","blocking":true,'
        '"validator":"scripts/governance/checks.py::check_engineering_change_contract",'
        '"verification":"avenize_governance.py:engineering.change.contract"}]}'
    ),
    ".github/PULL_REQUEST_TEMPLATE.md": (
        "## Change classification\n"
        "## Customer experience protection\n"
        "## Data and compatibility\n"
        "## Security and privacy\n"
        "## Verification performed\n"
        "## Rollout and recovery\n"
    ),
    "scripts/check_pr_change_contract.py": (
        "REQUIRED_SECTIONS\n"
        "def validate_body(\n"
        "BLOCKED: GITHUB_EVENT_PATH\n"
    ),
    "tests/test_pr_change_contract.py": (
        "class ChangeContractTests\n"
        "test_missing_required_section_fails\n"
        "test_missing_risk_tier_fails\n"
        "test_missing_owner_fails\n"
        "test_verification_must_use_explicit_status\n"
        "test_recovery_must_be_addressed\n"
    ),
    "tests/test_engineering_governance.py": (
        "class EngineeringChangeContractTests "
        "test_complete_contract_passes "
        "test_missing_required_asset_fails_closed "
        "test_missing_ci_enforcement_fails_closed "
        "test_missing_enforcement_registry_rule_fails_closed "
    ),
    ".github/workflows/ci.yml": (
        "jobs:\n"
        "  change-contract:\n"
        "    runs-on: ubuntu-latest\n"
        "    steps:\n"
        "      - name: Test change-contract validator\n"
        "        run: python3 -m unittest discover -s tests -p 'test_pr_change_contract.py'\n"
        "      - name: Require risk, customer impact, compatibility, verification and recovery\n"
        "        run: python3 scripts/check_pr_change_contract.py\n"
        "      - name: Test repository engineering governance contract\n"
        "        run: python3 -m unittest discover -s tests -p 'test_engineering_governance.py'\n"
        "      - name: Enforce repository engineering governance contract\n"
        "        run: python3 scripts/governance/avenize_governance.py engineering\n"
    ),
}


class GovernanceModeCoverageTests(unittest.TestCase):
    def test_engineering_ci_mode_executes_registry_parity_rule(self) -> None:
        self.assertIn(
            "governance.registry.consistency",
            avenize_governance.MODE_SUBSETS["engineering"],
        )


class EnforcementRegistryConsistencyTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        (self.root / "governance").mkdir(parents=True)
        self.registry_path = self.root / "governance" / "enforcement-registry.json"
        self.root_patch = patch.object(checks, "ROOT", self.root)
        self.governance_patch = patch.object(checks, "GOVERNANCE_DIR", self.root / "governance")
        self.root_patch.start()
        self.governance_patch.start()

    def tearDown(self) -> None:
        self.governance_patch.stop()
        self.root_patch.stop()
        self.temp.cleanup()

    def write_registry(self, rules=None) -> None:
        if rules is None:
            rules = [
                {
                    "rule_id": rule_id,
                    "layer": meta["layer"],
                    "severity": meta["severity"],
                    "blocking": meta["blocking"],
                    "validator": f"scripts/governance/checks.py::{meta['fn'].__name__}",
                    "verification": f"avenize_governance.py:{rule_id}",
                }
                for rule_id, meta in checks.CHECKS.items()
            ]
        self.registry_path.write_text(json.dumps({"rules": rules}), encoding="utf-8")

    def test_complete_registry_matches_all_executable_rules(self) -> None:
        self.write_registry()
        result = checks.check_enforcement_registry_consistency()
        self.assertEqual(result.status, "PASS")
        self.assertEqual(result.detail["rules_verified"], len(checks.CHECKS))

    def test_missing_executable_rule_fails_closed(self) -> None:
        self.write_registry([
            rule for rule_id, meta in checks.CHECKS.items()
            if rule_id != "ux.accessible_button_names"
            for rule in [{
                "rule_id": rule_id,
                "layer": meta["layer"],
                "severity": meta["severity"],
                "blocking": meta["blocking"],
                "validator": f"scripts/governance/checks.py::{meta['fn'].__name__}",
                "verification": f"avenize_governance.py:{rule_id}",
            }]
        ])
        result = checks.check_enforcement_registry_consistency()
        self.assertEqual(result.status, "FAIL")
        self.assertIn("ux.accessible_button_names", result.detail["missing_rules"])

    def test_metadata_mismatch_fails_closed(self) -> None:
        self.write_registry()
        data = json.loads(self.registry_path.read_text(encoding="utf-8"))
        data["rules"][0]["severity"] = "P4"
        self.registry_path.write_text(json.dumps(data), encoding="utf-8")
        result = checks.check_enforcement_registry_consistency()
        self.assertEqual(result.status, "FAIL")
        self.assertTrue(result.detail["metadata_mismatches"])

    def test_duplicate_rule_ids_fail_closed(self) -> None:
        self.write_registry()
        data = json.loads(self.registry_path.read_text(encoding="utf-8"))
        data["rules"].append(data["rules"][0])
        self.registry_path.write_text(json.dumps(data), encoding="utf-8")
        result = checks.check_enforcement_registry_consistency()
        self.assertEqual(result.status, "FAIL")
        self.assertTrue(result.detail["duplicate_rule_ids"])


class ContractManifestDeterminismTests(unittest.TestCase):
    def test_git_inspection_failure_is_unknown_and_blocking(self) -> None:
        with patch.object(
            checks,
            "_run",
            side_effect=[(0, "generator completed"), (127, "command not found: git")],
        ):
            result = checks.check_contract_manifest_deterministic()
        self.assertEqual(result.status, "UNKNOWN")
        self.assertEqual(result.severity, "P1")
        self.assertTrue(result.blocking)

    def test_generated_contract_diff_fails_determinism_check(self) -> None:
        with patch.object(
            checks,
            "_run",
            side_effect=[
                (0, "generator completed"),
                (0, "2\\t1\\tsupabase/contract/production_contract.json"),
            ],
        ):
            result = checks.check_contract_manifest_deterministic()
        self.assertEqual(result.status, "FAIL")
        self.assertTrue(result.blocking)


class EdgeSourceIntegrityTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        (self.root / "supabase" / "functions" / "active-function").mkdir(parents=True)
        (self.root / "supabase" / "constitution").mkdir(parents=True)
        (self.root / "governance").mkdir(parents=True)
        (self.root / "supabase" / "constitution" / "edge-function-manifest.json").write_text(
            '{"directory":["active-function"],"frontend_referenced":[]}', encoding="utf-8"
        )
        self.plan_path = self.root / "governance" / "edge_deployment_plan.json"
        self.plan_path.write_text(
            '{"deployed":[],"missing":[],"legacy_extra":[]}', encoding="utf-8"
        )
        self.root_patch = patch.object(checks, "ROOT", self.root)
        self.root_patch.start()

    def tearDown(self) -> None:
        self.root_patch.stop()
        self.temp.cleanup()

    def test_held_legacy_extra_must_keep_source_until_removal_is_authorized(self) -> None:
        self.plan_path.write_text(
            '{"deployed":[],"missing":[],"legacy_extra":[{"name":"held-live-function"}]}',
            encoding="utf-8",
        )
        result = checks.check_edge_source_integrity()
        self.assertEqual(result.status, "FAIL")
        self.assertEqual(
            result.detail["deployment_entries_without_source"]["legacy_extra"],
            ["held-live-function"],
        )

    def test_malformed_deployment_plan_fails_closed(self) -> None:
        self.plan_path.write_text('{"deployed":[],"missing":"not-an-array","legacy_extra":[]}', encoding="utf-8")
        result = checks.check_edge_source_integrity()
        self.assertEqual(result.status, "FAIL")
        self.assertTrue(result.detail["malformed_deployment_plan_entries"])

    def test_malformed_deployment_entry_fails_closed(self) -> None:
        self.plan_path.write_text('{"deployed":[null],"missing":[],"legacy_extra":[]}', encoding="utf-8")
        result = checks.check_edge_source_integrity()
        self.assertEqual(result.status, "FAIL")
        self.assertTrue(result.detail["malformed_deployment_plan_entries"])

    def test_complete_deployment_inventory_passes(self) -> None:
        result = checks.check_edge_source_integrity()
        self.assertEqual(result.status, "PASS")


class EngineeringChangeContractTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        for relative, content in FIXTURES.items():
            path = self.root / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content, encoding="utf-8")
        self.root_patch = patch.object(checks, "ROOT", self.root)
        self.root_patch.start()

    def tearDown(self) -> None:
        self.root_patch.stop()
        self.temp.cleanup()

    def test_complete_contract_passes(self) -> None:
        result = checks.check_engineering_change_contract()
        self.assertEqual(result.status, "PASS")
        self.assertTrue(result.blocking)
        self.assertEqual(result.detail["files_checked"], 8)

    def test_missing_required_asset_fails_closed(self) -> None:
        (self.root / ".github" / "PULL_REQUEST_TEMPLATE.md").unlink()
        result = checks.check_engineering_change_contract()
        self.assertEqual(result.status, "FAIL")
        self.assertTrue(result.blocking)
        self.assertIn(".github/PULL_REQUEST_TEMPLATE.md", result.detail["missing_files"])


    def test_missing_enforcement_registry_rule_fails_closed(self) -> None:
        registry = self.root / "governance" / "enforcement-registry.json"
        registry.write_text('{"rules": []}', encoding="utf-8")
        result = checks.check_engineering_change_contract()
        self.assertEqual(result.status, "FAIL")
        self.assertTrue(result.blocking)
        self.assertTrue(result.detail["incomplete_files"])

    def test_missing_ci_enforcement_fails_closed(self) -> None:
        workflow = self.root / ".github" / "workflows" / "ci.yml"
        workflow.write_text("change-contract:\n", encoding="utf-8")
        result = checks.check_engineering_change_contract()
        self.assertEqual(result.status, "FAIL")
        self.assertTrue(result.blocking)
        self.assertTrue(result.detail["incomplete_files"])

    def test_controls_in_other_jobs_do_not_satisfy_change_contract(self) -> None:
        workflow = self.root / ".github" / "workflows" / "ci.yml"
        workflow.write_text(
            "jobs:\n"
            "  change-contract:\n"
            "    runs-on: ubuntu-latest\n"
            "    steps: []\n"
            "  unrelated:\n"
            "    runs-on: ubuntu-latest\n"
            "    steps:\n"
            "      - name: Test change-contract validator\n"
            "        run: python3 -m unittest discover -s tests -p 'test_pr_change_contract.py'\n"
            "      - name: Require risk, customer impact, compatibility, verification and recovery\n"
            "        run: python3 scripts/check_pr_change_contract.py\n"
            "      - name: Test repository engineering governance contract\n"
            "        run: python3 -m unittest discover -s tests -p 'test_engineering_governance.py'\n"
            "      - name: Enforce repository engineering governance contract\n"
            "        run: python3 scripts/governance/avenize_governance.py engineering\n",
            encoding="utf-8",
        )
        result = checks.check_engineering_change_contract()
        self.assertEqual(result.status, "FAIL")
        self.assertTrue(result.blocking)
        self.assertTrue(result.detail["incomplete_files"])

    def test_comment_only_ci_markers_do_not_count_as_enforcement(self) -> None:
        workflow = self.root / ".github" / "workflows" / "ci.yml"
        workflow.write_text(
            "# - name: Test change-contract validator\n"
            "#   run: python3 -m unittest discover -s tests -p 'test_pr_change_contract.py'\n"
            "# - name: Require risk, customer impact, compatibility, verification and recovery\n"
            "#   run: python3 scripts/check_pr_change_contract.py\n"
            "# - name: Test repository engineering governance contract\n"
            "#   run: python3 -m unittest discover -s tests -p 'test_engineering_governance.py'\n"
            "# - name: Enforce repository engineering governance contract\n"
            "#   run: python3 scripts/governance/avenize_governance.py engineering\n",
            encoding="utf-8",
        )
        result = checks.check_engineering_change_contract()
        self.assertEqual(result.status, "FAIL")
        self.assertTrue(result.blocking)
        self.assertTrue(result.detail["incomplete_files"])


class GovernanceSeverityAccountingTests(unittest.TestCase):
    def test_empty_rule_results_block_release(self) -> None:
        with patch.object(avenize_governance, "CHECKS", {}):
            verdict = avenize_governance.compute({})
        self.assertEqual(verdict["result"], "RELEASE BLOCKED")
        self.assertEqual(
            verdict["blocking_unknown"][0]["rule"],
            "governance.no_rules_executed",
        )
        self.assertEqual(verdict["compliance_score"], 0.0)
        self.assertEqual(verdict["severity_counts"]["P0"], 1)

    def test_severity_counts_are_attributed_to_each_rule(self) -> None:
        metadata = {
            "a.critical": {"severity": "P0", "summary": "critical", "blocking": True},
            "b.high": {"severity": "P1", "summary": "high", "blocking": True},
            "c.medium": {"severity": "P2", "summary": "medium", "blocking": False},
            "d.low": {"severity": "P3", "summary": "low", "blocking": False},
            "e.info": {"severity": "P4", "summary": "info", "blocking": False},
        }
        results = {
            "a.critical": {"status": "FAIL", "blocking": True},
            "b.high": {"status": "UNKNOWN", "blocking": True},
            "c.medium": {"status": "PASS", "blocking": False},
            "d.low": {"status": "FAIL", "blocking": False},
            "e.info": {"status": "UNKNOWN", "blocking": False},
        }

        with patch.object(avenize_governance, "CHECKS", metadata):
            verdict = avenize_governance.compute(results)

        self.assertEqual(
            verdict["severity_counts"],
            {"P0": 1, "P1": 1, "P2": 0, "P3": 1, "P4": 1},
        )
        self.assertEqual(verdict["blocking_failures"][0]["severity"], "P0")
        self.assertEqual(verdict["blocking_unknown"][0]["severity"], "P1")
        self.assertEqual(
            [warning["severity"] for warning in verdict["warnings"]],
            ["P3", "P4"],
        )

    def test_p0_and_p1_block_even_when_registry_flag_is_false(self) -> None:
        metadata = {
            "critical": {"severity": "P0", "summary": "critical", "blocking": False},
            "high": {"severity": "P1", "summary": "high", "blocking": False},
            "medium": {"severity": "P2", "summary": "medium", "blocking": False},
            "elevated": {"severity": "P2", "summary": "elevated", "blocking": True},
            "malformed": {"severity": "P2", "summary": "malformed status", "blocking": True},
        }
        results = {
            "critical": {"status": "FAIL", "blocking": False},
            "high": {"status": "UNKNOWN", "blocking": False},
            "medium": {"status": "FAIL", "blocking": False},
            "elevated": {"status": "FAIL", "blocking": False},  # registry remains authoritative
            "malformed": {"status": "SKIPPED", "blocking": False},
        }

        with patch.object(avenize_governance, "CHECKS", metadata):
            verdict = avenize_governance.compute(results)

        self.assertEqual(
            [item["rule"] for item in verdict["blocking_failures"]],
            ["critical", "elevated"],
        )
        self.assertEqual(
            [item["rule"] for item in verdict["blocking_unknown"]],
            ["high", "malformed"],
        )
        self.assertEqual(
            [item["rule"] for item in verdict["warnings"]],
            ["medium"],
        )
        self.assertEqual(verdict["result"], "RELEASE BLOCKED")
        self.assertEqual(verdict["severity_counts"]["P2"], 2)


if __name__ == "__main__":
    unittest.main()
