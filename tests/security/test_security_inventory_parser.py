import importlib.util
from pathlib import Path
import unittest

MODULE_PATH = Path(__file__).resolve().parents[2] / "scripts" / "security_inventory.py"
SPEC = importlib.util.spec_from_file_location("security_inventory", MODULE_PATH)
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class SecurityInventoryParserTests(unittest.TestCase):
    def test_reads_create_function_and_options_before_as(self):
        sql = """
        CREATE FUNCTION public.before_body(
          p_business_id uuid,
          p_meta jsonb DEFAULT jsonb_build_object('x', 1)
        )
        RETURNS uuid
        LANGUAGE plpgsql
        SECURITY DEFINER
        SET search_path = public, pg_temp
        AS $fn$
        BEGIN
          IF auth.uid() IS NULL THEN RAISE EXCEPTION 'no caller'; END IF;
          RETURN p_business_id;
        END;
        $fn$;
        """
        functions = MODULE.split_functions(sql)
        self.assertEqual(len(functions), 1)
        self.assertEqual(functions[0]["name"], "before_body")
        result = MODULE.classify(functions[0])
        self.assertTrue(result["secdef"])
        self.assertTrue(result["sp_safe"])
        self.assertTrue(result["guarded"])

    def test_reads_create_or_replace_and_options_after_as(self):
        sql = """
        CREATE OR REPLACE FUNCTION public.after_body(p_id uuid)
        RETURNS uuid
        AS $body$ SELECT p_id; $body$
        LANGUAGE sql SECURITY DEFINER
        SET search_path = public, pg_temp;
        """
        functions = MODULE.split_functions(sql)
        self.assertEqual(len(functions), 1)
        result = MODULE.classify(functions[0])
        self.assertTrue(result["secdef"])
        self.assertTrue(result["sp_safe"])

    def test_ignores_non_public_schema(self):
        sql = """
        CREATE FUNCTION private.internal_helper(p_id uuid)
        RETURNS uuid LANGUAGE sql SECURITY DEFINER
        AS $$ SELECT p_id $$;
        """
        self.assertEqual(MODULE.split_functions(sql), [])


if __name__ == "__main__":
    unittest.main()
