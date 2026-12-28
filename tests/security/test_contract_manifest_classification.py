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

    def test_attack_matrix_p0_p1_functions_are_never_repairable(self) -> None:
        self.assertTrue(GENERATOR.ATTACK_MATRIX_CRITICAL_FUNCTIONS)
        for name in GENERATOR.ATTACK_MATRIX_CRITICAL_FUNCTIONS:
            with self.subTest(name=name):
                self.assertTrue(GENERATOR.is_security_sensitive(name, "function", ""))

    def test_api_key_permission_and_rate_limit_tables_are_security_sensitive(self) -> None:
        for name in ("api_keys", "kb_page_permissions", "rate_limits"):
            with self.subTest(name=name):
                self.assertTrue(GENERATOR.is_security_sensitive(name, "table", ""))

    def test_billing_and_authority_boundaries_are_security_sensitive(self) -> None:
        for name in (
            "check_ai_action_authority",
            "list_accessible_modules",
            "get_pending_approvals",
            "get_my_channels",
            "get_public_profile",
            "plan_price_cents",
            "payment_is_e2e_test",
        ):
            with self.subTest(name=name):
                self.assertTrue(GENERATOR.is_security_sensitive(name, "function", ""))

    def test_security_definer_after_dollar_body_is_detected(self) -> None:
        ddl = """
        CREATE OR REPLACE FUNCTION public.example_sensitive()
        RETURNS boolean AS $body$ SELECT true; $body$
        LANGUAGE sql SECURITY DEFINER;
        """
        self.assertTrue(GENERATOR.function_definition_has_security_controls("example_sensitive", ddl))

    def test_revokes_in_later_migrations_are_security_signals(self) -> None:
        acl = "REVOKE EXECUTE ON FUNCTION public.plan_price_cents(text,text) FROM anon;"
        self.assertTrue(GENERATOR.function_has_explicit_acl_restriction("plan_price_cents", acl))

    def test_integrity_seed_upsert_refreshes_contract_managed_columns(self) -> None:
        sql = GENERATOR.render_integrity_seed([
            {
                "kind": "function",
                "name": "plan_price_cents",
                "defined_in": "pricing.sql",
                "security_sensitive": True,
                "repairable": False,
                "signatures": ["p_plan_code text"],
            }
        ])
        self.assertIn("contract,contract_status) values", sql)
        self.assertIn("severity = excluded.severity", sql)
        self.assertIn("auto_repair = excluded.auto_repair", sql)
        self.assertIn("repair_action = excluded.repair_action", sql)
        self.assertIn("contract_status = 'registered'", sql)
        self.assertIn("contract_status is null", sql)
        self.assertIn("where contract_status = 'registered'", sql)
        self.assertIn("escape '" + "\\" + "'", sql)
        self.assertIn("'security_repair_required'", sql)

    def test_pure_helpers_remain_non_sensitive(self) -> None:
        for name in ("calculate_level", "col_text", "get_mime_category", "update_updated_at", "action_authority_rung_rank"):
            with self.subTest(name=name):
                self.assertFalse(GENERATOR.is_security_sensitive(name, "function", ""))


if __name__ == "__main__":
    unittest.main()
