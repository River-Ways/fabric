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
    def test_canonical_contract_path_is_defined(self) -> None:
        self.assertEqual(
            GENERATOR.CONTRACT_PATH,
            GENERATOR.CONTRACT_DIR / "production_contract.json",
        )

    def test_malformed_prior_contract_fails_closed(self) -> None:
        for malformed in ({}, {"objects": [None]}, {"objects": [{"security_sensitive": True}]}):
            with self.subTest(malformed=malformed):
                with self.assertRaises(ValueError):
                    GENERATOR.previously_sensitive_objects(malformed)

    def test_previously_sensitive_objects_are_never_downgraded_by_regeneration(self) -> None:
        prior = {
            "objects": [
                {"kind": "function", "name": "legacy_guard", "security_sensitive": True, "repairable": False},
                {"kind": "table", "name": "legacy_private", "security_sensitive": False, "repairable": False},
                {"kind": "function", "name": "ordinary_helper", "security_sensitive": False, "repairable": True},
            ]
        }
        self.assertEqual(
            GENERATOR.previously_sensitive_objects(prior),
            {("function", "legacy_guard"), ("table", "legacy_private")},
        )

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

    def test_security_definer_after_dollar_body_is_sensitive(self) -> None:
        migration = """
        CREATE OR REPLACE FUNCTION public.protected_action(p_id uuid)
        RETURNS void
        AS $function$
        BEGIN
          PERFORM 1;
        END;
        $function$
        LANGUAGE plpgsql SECURITY DEFINER;
        CREATE OR REPLACE FUNCTION public.unrelated_helper()
        RETURNS void
        LANGUAGE sql
        AS $ SELECT 1 $;
        """
        self.assertTrue(GENERATOR.is_security_sensitive("protected_action", "function", migration))
        self.assertFalse(GENERATOR.is_security_sensitive("unrelated_helper", "function", migration))

    def test_function_security_attribute_does_not_leak_across_same_migration(self) -> None:
        migration = """
        CREATE OR REPLACE FUNCTION public.public_helper()
        RETURNS integer
        LANGUAGE sql
        AS $ SELECT 1 $;
        CREATE OR REPLACE FUNCTION public.privileged_helper()
        RETURNS integer
        AS $body$ BEGIN RETURN 1; END; $body$
        LANGUAGE plpgsql SECURITY DEFINER;
        """
        self.assertFalse(GENERATOR.is_security_sensitive("public_helper", "function", migration))
        self.assertTrue(GENERATOR.is_security_sensitive("privileged_helper", "function", migration))

    def test_exact_function_execute_revocation_is_sensitive(self) -> None:
        migration = """
        CREATE FUNCTION public.read_sensitive_record(p_id uuid)
        RETURNS void LANGUAGE sql AS $ SELECT 1 $;
        REVOKE EXECUTE ON FUNCTION public.read_sensitive_record(uuid) FROM PUBLIC;
        """
        self.assertTrue(GENERATOR.is_security_sensitive("read_sensitive_record", "function", migration))

    def test_any_security_definer_overload_keeps_name_sensitive(self) -> None:
        migration = """
        CREATE OR REPLACE FUNCTION public.overloaded_action(p_id uuid)
        RETURNS void LANGUAGE sql SECURITY INVOKER AS $ SELECT 1 $;
        CREATE OR REPLACE FUNCTION public.overloaded_action(p_id uuid, p_force boolean)
        RETURNS void AS $body$ BEGIN RETURN; END; $body$
        LANGUAGE plpgsql SECURITY DEFINER;
        """
        self.assertTrue(
            GENERATOR.is_security_sensitive("overloaded_action", "function", migration)
        )

    def test_security_definer_overload_in_earlier_migration_is_not_hidden(self) -> None:
        earlier_migration = """
        CREATE OR REPLACE FUNCTION public.cross_migration_helper(p_id uuid)
        RETURNS void LANGUAGE plpgsql SECURITY DEFINER AS $body$
        BEGIN
          PERFORM 1;
        END;
        $body$;
        """
        later_migration = """
        CREATE OR REPLACE FUNCTION public.cross_migration_helper()
        RETURNS integer LANGUAGE sql SECURITY INVOKER AS $body$ SELECT 1 $body$;
        """
        self.assertTrue(
            GENERATOR.is_security_sensitive(
                "cross_migration_helper",
                "function",
                later_migration,
                earlier_migration + later_migration,
            )
        )

        def test_exact_privilege_grant_in_later_migration_is_sensitive(self) -> None:
        definition = """
        CREATE FUNCTION public.later_hardened_rpc(p_id uuid)
        RETURNS void LANGUAGE sql AS $ SELECT 1 $;
        """
        later_grant = """
        GRANT EXECUTE ON FUNCTION public.later_hardened_rpc(uuid) TO authenticated;
        REVOKE ALL ON FUNCTION public.later_hardened_rpc(uuid) FROM PUBLIC;
        """
        self.assertTrue(
            GENERATOR.is_security_sensitive(
                "later_hardened_rpc", "function", definition, later_grant
            )
        )

    def test_unrelated_later_grant_does_not_contaminate_function(self) -> None:
        definition = """
        CREATE FUNCTION public.ordinary_rpc()
        RETURNS void LANGUAGE sql AS $ SELECT 1 $;
        """
        later_grant = """
        REVOKE ALL ON FUNCTION public.protected_rpc(uuid) FROM PUBLIC;
        """
        self.assertFalse(
            GENERATOR.is_security_sensitive(
                "ordinary_rpc", "function", definition, later_grant
            )
        )

    def test_high_impact_tenant_finance_and_legal_tables_are_security_sensitive(self) -> None:
        names = (
            "kb_page_permissions",
            "riverways_account_types",
            "account_deletion_requests",
            "accounts",
            "customer_success_accounts",
            "business_entitlements",
            "business_product_entitlements",
            "business_subscriptions",
            "business_feature_overrides",
            "payment_transactions",
            "payment_webhook_events",
            "payment_refunds",
            "payment_requests",
            "payment_gateways",
            "payment_providers",
            "subscription_invoices",
            "subscription_payments",
            "subscription_provider_attempts",
            "organization_memberships",
            "organization_data_retention_policies",
            "organization_legal_holds",
            "bank_accounts",
            "bank_transactions",
            "account_balances",
            "loan_repayments",
            "rent_payments",
            "functional_roles",
            "avenize_bank_accounts",
            "avenize_bank_reconciliations",
            "avenize_event_subscriptions",
            "avenize_financial_controls",
            "avenize_inventory_ledger",
            "avenize_payment_allocations",
            "avenize_payroll_lines",
            "avenize_payroll_runs",
            "customer_cost_ledger",
            "e_invoices",
            "expense_categories",
            "expense_claims",
            "invoice_items",
            "invoices",
            "leave_balances",
            "leave_request_history",
            "leave_requests",
            "leave_types",
            "payroll_items",
            "payroll_records",
            "payroll_runs",
            "platform_payment_instructions",
            "push_subscriptions",
            "recurring_expenses",
            "vendor_invoices",
        )
        for name in names:
            with self.subTest(name=name):
                self.assertTrue(GENERATOR.is_security_sensitive(name, "table", ""))

    def test_team_membership_and_staff_activation_guards_are_security_sensitive(self) -> None:
        for name in ("can_add_team_member", "sync_staff_active_flag"):
            with self.subTest(name=name):
                self.assertTrue(GENERATOR.is_security_sensitive(name, "function", ""))

    def test_staff_identity_scope_guard_is_security_sensitive(self) -> None:
        # This SECURITY INVOKER trigger function protects staff identity and tenant boundaries.
        self.assertTrue(GENERATOR.is_security_sensitive("guard_staff_identity_scope", "function", ""))

    def test_pure_helpers_remain_non_sensitive(self) -> None:
        for name in ("calculate_level", "col_text", "get_mime_category", "update_updated_at", "action_authority_rung_rank"):
            with self.subTest(name=name):
                self.assertFalse(GENERATOR.is_security_sensitive(name, "function", ""))


if __name__ == "__main__":
    unittest.main()
