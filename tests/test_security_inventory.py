import tempfile
import unittest
from pathlib import Path

from scripts import security_inventory


class SecurityInventoryTests(unittest.TestCase):
    def test_token_text_is_not_an_identity_signal(self):
        function = {
            "name": "sensitive_lookup",
            "params": "p_business_id uuid",
            "body": "IF supplied_token IS NULL THEN RAISE EXCEPTION 'missing'; END IF;",
            "tail": "SECURITY DEFINER SET search_path = public",
        }
        result = security_inventory.classify(function)
        self.assertFalse(result["identity_signal"])
        self.assertIn("BUSINESS_ID_NO_SIGNAL_CANDIDATE", result["flags"])

    def test_auth_uid_is_only_reported_as_a_signal(self):
        function = {
            "name": "tenant_lookup",
            "params": "p_business_id uuid",
            "body": "IF auth.uid() IS NULL THEN RAISE EXCEPTION 'denied'; END IF;",
            "tail": "SECURITY DEFINER SET search_path = public",
        }
        result = security_inventory.classify(function)
        self.assertTrue(result["identity_signal"])
        self.assertNotIn("BUSINESS_ID_NO_SIGNAL_CANDIDATE", result["flags"])

    def test_grant_and_revoke_events_keep_exact_overload_signatures_and_order(self):
        sql = """
        GRANT EXECUTE ON FUNCTION public.lookup(uuid) TO authenticated;
        REVOKE EXECUTE ON FUNCTION public.lookup(uuid) FROM authenticated;
        GRANT EXECUTE ON FUNCTION public.lookup(uuid, text) TO service_role;
        REVOKE ALL ON FUNCTION public.save_transcript(uuid, text, text, integer, jsonb, text, text[]) FROM PUBLIC, service_role;
        """
        with tempfile.TemporaryDirectory() as directory:
            migration = Path(directory) / "202611140001_security.sql"
            migration.write_text(sql, encoding="utf-8")
            events = security_inventory.collect_explicit_privilege_events([str(migration)])

        self.assertEqual(
            [(event["operation"], event["signature"], event["roles"]) for event in events],
            [
                ("GRANT", "public.lookup(uuid)", "authenticated"),
                ("REVOKE", "public.lookup(uuid)", "authenticated"),
                ("GRANT", "public.lookup(uuid, text)", "service_role"),
                ("REVOKE", "public.save_transcript(uuid, text, text, integer, jsonb, text, text[])", "PUBLIC, service_role"),
            ],
        )

    def test_unmodeled_privilege_and_function_lifecycle_statements_are_surfaced(self):
        sql = """
        ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT EXECUTE ON FUNCTIONS TO authenticated;
        GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO anon;
        ALTER FUNCTION public.lookup(uuid) SECURITY DEFINER;
        DROP FUNCTION public.old_lookup(uuid);
        GRANT EXECUTE ON FUNCTION public.lookup(uuid) TO authenticated;
        """
        with tempfile.TemporaryDirectory() as directory:
            migration = Path(directory) / "202611140002_acl_edges.sql"
            migration.write_text(sql, encoding="utf-8")
            findings = security_inventory.collect_unmodeled_acl_statements([str(migration)])

        statements = [finding["statement"] for finding in findings]
        self.assertEqual(len(statements), 4)
        self.assertTrue(any("ALTER DEFAULT PRIVILEGES" in item for item in statements))
        self.assertTrue(any("ON ALL FUNCTIONS" in item for item in statements))
        self.assertTrue(any("ALTER FUNCTION" in item for item in statements))
        self.assertTrue(any("DROP FUNCTION" in item for item in statements))

    def test_create_function_without_or_replace_is_detected(self):
        sql = """
        CREATE FUNCTION public.first_definition(p_business_id uuid)
        RETURNS integer AS $body$ SELECT 1; $body$
        LANGUAGE sql SECURITY DEFINER SET search_path = public, pg_temp;
        """
        functions = security_inventory.split_functions(sql)
        self.assertEqual(len(functions), 1)
        result = security_inventory.classify(functions[0])
        self.assertTrue(result["secdef"])
        self.assertTrue(result["has_search_path"])

    def test_security_options_before_as_are_detected(self):
        sql = """
        CREATE OR REPLACE FUNCTION public.sensitive_lookup(p_business_id uuid)
        RETURNS integer
        LANGUAGE plpgsql
        SECURITY DEFINER
        SET search_path TO public, pg_temp
        AS $ BEGIN RETURN 1; END; $;
        """
        functions = security_inventory.split_functions(sql)
        self.assertEqual(len(functions), 1)
        result = security_inventory.classify(functions[0])
        self.assertTrue(result["secdef"])
        self.assertTrue(result["has_search_path"])
        self.assertTrue(result["has_business_id"])

    def test_security_options_after_as_are_detected(self):
        sql = """
        CREATE OR REPLACE FUNCTION public.transcript_guard(p_meeting_id uuid)
        RETURNS integer AS $function$ BEGIN RETURN 1; END; $function$
        LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;
        """
        functions = security_inventory.split_functions(sql)
        self.assertEqual(len(functions), 1)
        result = security_inventory.classify(functions[0])
        self.assertTrue(result["secdef"])
        self.assertTrue(result["has_search_path"])

    def test_overloaded_function_declarations_remain_separate_textual_candidates(self):
        sql = """
        CREATE OR REPLACE FUNCTION public.lookup(p_business_id uuid)
        RETURNS integer AS $$ SELECT 1; $$ LANGUAGE sql SECURITY DEFINER;
        CREATE OR REPLACE FUNCTION public.lookup(p_business_id uuid, p_kind text)
        RETURNS integer AS $$ SELECT 2; $$ LANGUAGE sql SECURITY DEFINER;
        """
        functions = security_inventory.split_functions(sql)
        self.assertEqual(len(functions), 2)
        self.assertNotEqual(functions[0]["params"], functions[1]["params"])


if __name__ == "__main__":
    unittest.main()
