"""Regression tests for the repository-level engineering change-control gate."""
from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts" / "governance"))

import checks  # noqa: E402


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
        "class EngineeringChangeContractTests\\n"
        "test_complete_contract_passes\\n"
        "test_missing_required_asset_fails_closed\\n"
        "test_missing_ci_enforcement_fails_closed\\n"
        "test_missing_enforcement_registry_rule_fails_closed\\n"
    ),
    ".github/workflows/ci.yml": (
        "change-contract:\n"
        "python3 -m unittest discover -s tests -p 'test_pr_change_contract.py'\n"
        "python3 scripts/check_pr_change_contract.py\n"
        "python3 scripts/governance/avenize_governance.py engineering\n"
    ),
}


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


if __name__ == "__main__":
    unittest.main()
