import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts"))
from generate_contract_manifest import (
    build_contract_rule_prune_statement,
    iter_function_defs,
    is_security_sensitive,
)


class ContractSecurityClassificationTests(unittest.TestCase):
    def test_unrelated_migration_policy_and_revoke_do_not_taint_function(self):
        migration = """
        CREATE OR REPLACE FUNCTION public.monthly_summary()
        RETURNS jsonb
        LANGUAGE plpgsql
        AS $body$
        BEGIN
          RETURN '{}'::jsonb;
        END;
        $body$;
        REVOKE ALL ON FUNCTION public.monthly_summary() FROM PUBLIC;
        CREATE POLICY member_read ON public.monthly_summaries
          FOR SELECT TO authenticated USING (true);
        """
        definitions = list(iter_function_defs(migration))
        self.assertEqual(len(definitions), 1)
        name, _args, header = definitions[0]
        self.assertEqual(name, "monthly_summary")
        self.assertFalse(is_security_sensitive(name, "function", header))

    def test_security_definer_in_function_header_is_sensitive(self):
        migration = """
        CREATE OR REPLACE FUNCTION public.write_audit_event()
        RETURNS void
        LANGUAGE plpgsql
        SECURITY DEFINER
        SET search_path = public, pg_temp
        AS $body$
        BEGIN
          RETURN;
        END;
        $body$;
        """
        name, _args, header = list(iter_function_defs(migration))[0]
        self.assertTrue(is_security_sensitive(name, "function", header))

    def test_security_definer_after_function_body_is_sensitive(self):
        migration = """
        CREATE OR REPLACE FUNCTION public.accept_portal_invitation(p_token text)
        RETURNS uuid
        AS $body$
        BEGIN
          RETURN NULL;
        END;
        $body$
        LANGUAGE plpgsql
        SECURITY DEFINER;
        """
        name, _args, header = list(iter_function_defs(migration))[0]
        self.assertIn("SECURITY DEFINER", header.upper())
        self.assertTrue(is_security_sensitive(name, "function", header))

    def test_security_phrase_inside_function_body_does_not_taint_plain_function(self):
        migration = """
        CREATE OR REPLACE FUNCTION public.describe_policy()
        RETURNS text
        AS $body$
        BEGIN
          RETURN 'SECURITY DEFINER';
        END;
        $body$
        LANGUAGE plpgsql;
        """
        name, _args, header = list(iter_function_defs(migration))[0]
        self.assertNotIn("SECURITY DEFINER", header.upper())
        self.assertFalse(is_security_sensitive(name, "function", header))

    def test_function_without_as_does_not_consume_next_statement(self):
        migration = """
        CREATE FUNCTION public.plain_sql()
        RETURNS text
        LANGUAGE sql
        RETURN 'ordinary';
        CREATE FUNCTION public.secure_sql()
        RETURNS text
        AS $body$ SELECT 'secure' $body$
        LANGUAGE sql
        SECURITY DEFINER;
        """
        definitions = list(iter_function_defs(migration))
        self.assertEqual(len(definitions), 2)
        self.assertFalse(is_security_sensitive(definitions[0][0], "function", definitions[0][2]))
        self.assertTrue(is_security_sensitive(definitions[1][0], "function", definitions[1][2]))

    def test_prefixed_sql_string_body_preserves_trailing_security_option(self):
        migration = """
        CREATE FUNCTION public.secure_c_function()
        RETURNS text
        AS E'SELECT 1'
        LANGUAGE c
        SECURITY DEFINER;
        """
        name, _args, header = list(iter_function_defs(migration))[0]
        self.assertTrue(is_security_sensitive(name, "function", header))

    def test_sensitive_function_names_remain_fail_closed(self):
        self.assertTrue(is_security_sensitive("get_current_staff", "function", ""))
        self.assertTrue(is_security_sensitive("is_platform_admin", "function", ""))

    def test_plain_function_is_not_sensitive_just_because_migration_has_policy(self):
        header = "CREATE FUNCTION public.calculate_margin(p_cost numeric) RETURNS numeric LANGUAGE sql"
        self.assertFalse(is_security_sensitive("calculate_margin", "function", header))

    def test_authority_helper_name_is_not_mistaken_for_auth_control(self):
        self.assertFalse(is_security_sensitive("action_authority_rung_rank", "function", ""))
        self.assertFalse(is_security_sensitive("export_authority_for_user", "function", ""))
        self.assertTrue(is_security_sensitive("check_auth_rate_limit", "function", ""))

    def test_contract_rule_prune_sql_uses_unambiguous_prefix_match(self):
        statement = build_contract_rule_prune_statement([
            "contract_table__businesses",
            "contract_function__accept_portal_invitation",
        ])
        self.assertIn("left(rule_key, 9) = 'contract_'", statement)
        self.assertIn("contract_table__businesses", statement)
        self.assertNotIn(" escape ", statement.lower())

    def test_authority_and_financial_control_objects_remain_nonrepairable(self):
        for name, kind in (
            ("ai_capability_authorities", "table"),
            ("authority_graph", "table"),
            ("assert_business_access", "function"),
            ("has_business_role", "function"),
            ("avenize_post_journal_entry", "function"),
            ("avenize_allocate_payment", "function"),
            ("account_deletion_retention_check", "function"),
            ("create_organization_legal_hold", "function"),
        ):
            with self.subTest(name=name):
                self.assertTrue(is_security_sensitive(name, kind, ""))

    def test_non_security_authority_helper_stays_repairable(self):
        self.assertFalse(is_security_sensitive("action_authority_rung_rank", "function", ""))
        self.assertFalse(is_security_sensitive("export_authority_for_user", "function", ""))


if __name__ == "__main__":
    unittest.main()
