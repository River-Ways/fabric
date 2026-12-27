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

    def test_recognizes_centralized_business_access_guard(self):
        sql = """
        CREATE FUNCTION public.read_business(p_business_id uuid)
        RETURNS jsonb
        LANGUAGE plpgsql SECURITY DEFINER
        SET search_path = public, pg_temp
        AS $fn$
        BEGIN
          PERFORM public.assert_business_access(p_business_id);
          RETURN '{}'::jsonb;
        END;
        $fn$;
        """
        function = MODULE.split_functions(sql)[0]
        result = MODULE.classify(function)
        self.assertTrue(result["guarded"])
        self.assertNotIn("BIZID_UNGUARDED", result["flags"])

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

    def test_identity_arguments_ignore_parameter_names_and_defaults(self):
        named = "p_business_id uuid, p_meta jsonb DEFAULT jsonb_build_object('x', 1)"
        unnamed = "uuid, jsonb"
        self.assertEqual(MODULE.normalize_identity_args(named), MODULE.normalize_identity_args(unnamed))

    def test_function_identity_key_deduplicates_parameter_names_and_defaults(self):
        first = {"schema": "public", "name": "example", "params": "p_business_id uuid, p_limit integer DEFAULT 10"}
        second = {"schema": "public", "name": "example", "params": "uuid, integer"}
        self.assertEqual(MODULE.function_identity_key(first), MODULE.function_identity_key(second))

    def test_function_identity_key_preserves_overloads(self):
        uuid_fn = {"schema": "public", "name": "example", "params": "p_id uuid"}
        text_fn = {"schema": "public", "name": "example", "params": "p_id text"}
        self.assertNotEqual(MODULE.function_identity_key(uuid_fn), MODULE.function_identity_key(text_fn))

    def test_definition_normalization_ignores_sql_whitespace_but_preserves_literals(self):
        compact = "SELECT a,b FROM t WHERE x=y;"
        spaced = "SELECT a, b FROM t WHERE x = y;"
        self.assertEqual(
            MODULE._normalize_definition_fragment(compact),
            MODULE._normalize_definition_fragment(spaced),
        )
        literal_a = "SELECT 'a, b'::text"
        literal_b = "SELECT 'a,b'::text"
        self.assertNotEqual(
            MODULE._normalize_definition_fragment(literal_a),
            MODULE._normalize_definition_fragment(literal_b),
        )

    def test_compare_install_definitions_reports_missing_stale_and_extra(self):
        latest = {
            ("public", "missing", "uuid"): {
                "params": "p_id uuid", "body": "SELECT 1", "options": "SECURITY DEFINER"
            },
            ("public", "stale", "text"): {
                "params": "p_id text", "body": "SELECT 2", "options": "SECURITY DEFINER"
            },
            ("public", "current", "uuid"): {
                "params": "p_id uuid", "body": "SELECT 3", "options": "SECURITY DEFINER"
            },
        }
        runnable = {
            ("public", "stale", "text"): {
                "params": "p_id text", "body": "SELECT 1", "options": "SECURITY DEFINER"
            },
            ("public", "current", "uuid"): {
                "params": "p_id uuid", "body": "SELECT 3", "options": "SECURITY DEFINER"
            },
            ("public", "extra", "uuid"): {
                "params": "p_id uuid", "body": "SELECT 4", "options": "SECURITY DEFINER"
            },
        }
        drift = MODULE.compare_install_definitions(latest, runnable)
        self.assertEqual(drift[("public", "missing", "uuid")]["state"], "missing")
        self.assertEqual(drift[("public", "stale", "text")]["state"], "stale")
        self.assertEqual(drift[("public", "extra", "uuid")]["state"], "extra")
        self.assertNotIn(("public", "current", "uuid"), drift)

    def test_identity_arguments_preserve_multiword_and_array_types(self):
        params = "double precision, timestamp with time zone, text[], p_amount numeric(10,2)"
        self.assertEqual(
            MODULE.normalize_identity_args(params),
            "double precision,timestamp with time zone,text[],numeric(10,2)",
        )

    def test_drop_function_removes_matching_public_identity(self):
        sql = """
        DROP FUNCTION IF EXISTS public.example(p_id uuid, p_limit integer) CASCADE;
        DROP FUNCTION public.no_args();
        DROP FUNCTION private.internal_helper(uuid);
        """
        drops = MODULE.split_dropped_function_identities(sql)
        keys = [key for _, key in drops]
        self.assertIn(("public", "example", "uuid,integer"), keys)
        self.assertIn(("public", "no_args", ""), keys)
        self.assertNotIn(("private", "internal_helper", "uuid"), keys)

    def test_archive_payload_is_read_without_its_non_runnable_header(self):
        import tempfile
        from pathlib import Path
        header = "-- Do not move into supabase/migrations or replay against any database.\n\n"
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "20260901000000_example.sql.txt"
            path.write_text("-- ARCHIVAL COPY ONLY\n" + header + "CREATE FUNCTION public.archived_fn() RETURNS int AS $$ SELECT 1 $$ LANGUAGE sql;", encoding="utf-8")
            self.assertIn("CREATE FUNCTION public.archived_fn", MODULE.read_sql_source(str(path)))

    def test_archived_version_sorts_after_mutable_file_with_same_version(self):
        migration = "supabase/migrations/20260901000000_example.sql"
        archive = "docs/security/migration-ledger-archive/20260901000000_example.sql.txt"
        self.assertLess(MODULE.migration_order(migration), MODULE.migration_order(archive))


if __name__ == "__main__":
    unittest.main()
