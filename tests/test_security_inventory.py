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
            ],
        )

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
