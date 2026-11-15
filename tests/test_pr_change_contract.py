"""Unit tests for the Avenize pull-request change contract validator."""
from __future__ import annotations

import unittest

from scripts.check_pr_change_contract import validate_body


VALID_BODY = """## Summary
Documentation-only governance update.

## Change classification
- Risk tier: R2 Standard
- Accountable owner: Avenize engineering owner
- Implementing author/agent: ChatGPT-assisted implementation

## Scope and impact
Only governance documents and the PR template. No runtime or customer data changes.

## Customer experience protection
No runtime behavior changes; no customer workflow changes.

## Data and compatibility
No schema, API, event or stored-data changes.

## Security and privacy
No credentials, customer data or runtime security boundaries changed.

## Verification performed
- Documentation read-back: PASS
- Runtime tests: NOT APPLICABLE

## Rollout and recovery
No runtime rollout. Revert the documentation commit if needed; rollback is not required for runtime services.

## Remaining risks, exceptions and blockers
Independent review and CI execution remain BLOCKED.
"""


class ChangeContractTests(unittest.TestCase):
    def test_complete_contract_passes(self) -> None:
        self.assertEqual(validate_body(VALID_BODY), [])

    def test_missing_required_section_fails(self) -> None:
        body = VALID_BODY.replace("## Security and privacy\nNo credentials, customer data or runtime security boundaries changed.\n\n", "")
        self.assertTrue(any("missing required section: ## Security and privacy" in item for item in validate_body(body)))

    def test_missing_risk_tier_fails(self) -> None:
        body = VALID_BODY.replace("- Risk tier: R2 Standard\n", "")
        self.assertTrue(any("Risk tier" in item for item in validate_body(body)))

    def test_missing_owner_fails(self) -> None:
        body = VALID_BODY.replace("- Accountable owner: Avenize engineering owner\n", "- Accountable owner:\n")
        self.assertTrue(any("Accountable owner" in item for item in validate_body(body)))

    def test_placeholder_only_section_fails(self) -> None:
        body = VALID_BODY.replace("No runtime behavior changes; no customer workflow changes.", "<!-- explain customer impact -->")
        self.assertTrue(any("section has no substantive content: ## Customer experience protection" in item for item in validate_body(body)))

    def test_verification_must_use_explicit_status(self) -> None:
        body = VALID_BODY.replace("- Documentation read-back: PASS", "- Documentation read-back: looks good")
        body = body.replace("- Runtime tests: NOT APPLICABLE", "- Runtime tests: not performed")
        self.assertTrue(any("explicit evidence status" in item for item in validate_body(body)))

    def test_placeholder_owner_is_rejected(self) -> None:
        body = VALID_BODY.replace("Accountable owner: Avenize engineering owner", "Accountable owner: TBD")
        self.assertTrue(any("real value for Accountable owner" in item for item in validate_body(body)))

    def test_status_word_without_a_result_value_is_rejected(self) -> None:
        body = VALID_BODY.replace(
            "- Documentation read-back: PASS",
            "- Documentation read-back: The PASS keyword appears but the check was not run",
        )
        body = body.replace("- Runtime tests: NOT APPLICABLE", "- Runtime tests: not performed")
        self.assertTrue(any("explicit status" in item for item in validate_body(body)))

    def test_duplicate_required_heading_is_rejected(self) -> None:
        body = VALID_BODY + "\\n## Summary\\nTBD\\n"
        self.assertTrue(any("duplicate required section: ## Summary" in item for item in validate_body(body)))

    def test_placeholder_only_section_is_rejected(self) -> None:
        body = VALID_BODY.replace(
            "Documentation-only governance update.",
            "TBD",
        )
        self.assertTrue(any("section has no substantive content: ## Summary" in item for item in validate_body(body)))

    def test_recovery_must_be_addressed(self) -> None:
        body = VALID_BODY.replace("Revert the documentation commit if needed; rollback is not required for runtime services.", "Nothing to do.")
        self.assertTrue(any("rollback/forward recovery" in item for item in validate_body(body)))


if __name__ == "__main__":
    unittest.main()
