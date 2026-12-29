#!/usr/bin/env python3
"""Regression tests for conservative production-contract security classification."""
from __future__ import annotations

import importlib.util
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[2] / "scripts" / "generate_contract_manifest.py"
SPEC = importlib.util.spec_from_file_location("generate_contract_manifest", SCRIPT)
GENERATOR = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
SPEC.loader.exec_module(GENERATOR)


class ContractManifestClassificationTests(unittest.TestCase):
    def test_financial_and_subscription_operations_are_security_sensitive(self) -> None:
        for name in (
            "cancel_payment_request",
            "cancel_subscription",
            "confirm_plan_payment",
            "enforce_payment_transaction_transition",
            "get_account_balance",
            "update_subscription_from_webhook",
        ):
            with self.subTest(name=name):
                self.assertTrue(GENERATOR.is_security_sensitive(name, "function", ""))

    def test_approval_hr_and_automation_operations_are_security_sensitive(self) -> None:
        for name in (
            "approve_time_off",
            "deny_time_off",
            "add_manual_time_entry",
            "execute_automation_action",
            "send_notification",
            "trigger_webhook",
        ):
            with self.subTest(name=name):
                self.assertTrue(GENERATOR.is_security_sensitive(name, "function", ""))

    def test_identity_and_authority_tables_are_security_sensitive(self) -> None:
        for name in ("staff", "businesses", "ai_capability_authorities", "authority_graph"):
            with self.subTest(name=name):
                self.assertTrue(GENERATOR.is_security_sensitive(name, "table", ""))

    def test_generic_portal_sso_and_session_tables_are_not_overclassified(self) -> None:
        for name in ("portal_accounts", "portal_comments", "sso_connections", "sso_sessions", "session_registrations"):
            with self.subTest(name=name):
                self.assertFalse(GENERATOR.is_security_sensitive(name, "table", ""))

    def test_sensitive_control_tables_remain_protected(self) -> None:
        for name in ("rate_limits", "platform_admins", "riverways_admins", "staff_hr_sensitive"):
            with self.subTest(name=name):
                self.assertTrue(GENERATOR.is_security_sensitive(name, "table", ""))

    def test_pure_helpers_remain_non_sensitive(self) -> None:
        for name in ("calculate_level", "col_text", "get_mime_category", "update_updated_at", "action_authority_rung_rank"):
            with self.subTest(name=name):
                self.assertFalse(GENERATOR.is_security_sensitive(name, "function", ""))


if __name__ == "__main__":
    unittest.main()
