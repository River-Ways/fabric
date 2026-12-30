import importlib.util
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def load_module(name: str, relative_path: str):
    spec = importlib.util.spec_from_file_location(name, ROOT / relative_path)
    module = importlib.util.module_from_spec(spec)
    assert spec and spec.loader
    spec.loader.exec_module(module)
    return module


class MigrationAttributionTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.migrations = Path(self.temp.name)
        self.contract_generator = load_module(
            "avenize_contract_manifest_generator",
            "scripts/generate_contract_manifest.py",
        )
        self.manifest_generator = load_module(
            "avenize_supabase_manifest_generator",
            "scripts/generate_supabase_manifests.py",
        )
        self.contract_generator.MIGRATIONS = self.migrations
        self.manifest_generator.MIGRATIONS = self.migrations

    def tearDown(self):
        self.temp.cleanup()

    def write_migration(self, name: str, sql: str):
        (self.migrations / name).write_text(sql, encoding="utf-8")

    def test_if_not_exists_preserves_first_table_definition(self):
        self.write_migration(
            "001_initial.sql",
            "CREATE TABLE IF NOT EXISTS public.comment_attachments (id uuid);\n",
        )
        self.write_migration(
            "002_repair.sql",
            "CREATE TABLE IF NOT EXISTS public.comment_attachments (id uuid, note text);\n",
        )

        tables, _views, _functions, _buckets = self.contract_generator.parse_migrations()

        self.assertEqual(
            tables["comment_attachments"],
            "001_initial.sql",
            "A later CREATE TABLE IF NOT EXISTS is a no-op, not a new origin.",
        )

    def test_drop_then_if_not_exists_recreation_updates_table_origin(self):
        self.write_migration(
            "001_initial.sql",
            "CREATE TABLE IF NOT EXISTS public.rebuilt (id uuid);\n",
        )
        self.write_migration(
            "002_rebuild.sql",
            "DROP TABLE IF EXISTS public.rebuilt;\n"
            "CREATE TABLE IF NOT EXISTS public.rebuilt (id uuid, label text);\n",
        )

        tables, _views, _functions, _buckets = self.contract_generator.parse_migrations()

        self.assertEqual(tables["rebuilt"], "002_rebuild.sql")

    def test_quoted_policy_names_are_included_and_recreated_origin_wins(self):
        self.write_migration(
            "001_initial.sql",
            'CREATE POLICY "comment attachments read" ON public.comment_attachments FOR SELECT USING (true);\n',
        )
        self.write_migration(
            "002_repair.sql",
            'DROP POLICY IF EXISTS "comment attachments read" ON public.comment_attachments;\n'
            'CREATE POLICY "comment attachments read" ON public.comment_attachments FOR SELECT USING (true);\n',
        )

        policies = self.manifest_generator.scan_migration_patterns()["policies"]

        self.assertEqual(len(policies), 1)
        self.assertEqual(policies[0]["policy"], "comment attachments read")
        self.assertEqual(policies[0]["defined_in"], "002_repair.sql")

    def test_if_not_exists_index_keeps_first_origin_unless_dropped(self):
        self.write_migration(
            "001_initial.sql",
            "CREATE INDEX IF NOT EXISTS idx_comment_attachments ON public.comment_attachments(comment_id);\n"
            "CREATE INDEX IF NOT EXISTS idx_rebuild ON public.rebuilt(id);\n",
        )
        self.write_migration(
            "002_repair.sql",
            "CREATE INDEX IF NOT EXISTS idx_comment_attachments ON public.comment_attachments(comment_id);\n"
            "DROP INDEX CONCURRENTLY IF EXISTS public.idx_rebuild;\n"
            "CREATE INDEX IF NOT EXISTS idx_rebuild ON public.rebuilt(id);\n",
        )
        self.write_migration(
            "003_rebuild.sql",
            "CREATE INDEX IF NOT EXISTS idx_comment_attachments ON public.comment_attachments(comment_id);\n"
            "CREATE INDEX IF NOT EXISTS idx_rebuild ON public.rebuilt(id);\n",
        )

        indexes = {
            item["index"]: item["defined_in"]
            for item in self.manifest_generator.scan_migration_patterns()["indexes"]
        }

        self.assertEqual(indexes["idx_comment_attachments"], "001_initial.sql")
        self.assertEqual(indexes["idx_rebuild"], "002_repair.sql")



    def test_create_then_drop_table_in_same_migration_leaves_no_table(self):
        self.write_migration(
            "001_ordered_ddl.sql",
            "CREATE TABLE IF NOT EXISTS public.transient_table (id uuid);\n"
            "DROP TABLE IF EXISTS public.transient_table;\n",
        )

        tables, _views, _functions, _buckets = self.contract_generator.parse_migrations()

        self.assertNotIn("transient_table", tables)

    def test_drop_then_create_trigger_records_recreation_migration(self):
        self.write_migration(
            "001_initial.sql",
            "CREATE TRIGGER tenant_guard BEFORE INSERT ON public.notifications "
            "FOR EACH ROW EXECUTE FUNCTION public.guard_tenant();\n",
        )
        self.write_migration(
            "002_repair.sql",
            "DROP TRIGGER IF EXISTS tenant_guard ON public.notifications;\n"
            "CREATE TRIGGER tenant_guard BEFORE INSERT ON public.notifications "
            "FOR EACH ROW EXECUTE FUNCTION public.guard_tenant();\n",
        )

        triggers = self.manifest_generator.scan_migration_patterns()["triggers"]

        self.assertEqual(len(triggers), 1)
        self.assertEqual(triggers[0]["defined_in"], "002_repair.sql")

    def test_drop_after_create_policy_removes_policy_from_manifest(self):
        self.write_migration(
            "001_ordered_policy.sql",
            "CREATE POLICY transient_policy ON public.example FOR SELECT USING (true);\n"
            "DROP POLICY IF EXISTS transient_policy ON public.example;\n",
        )

        policies = self.manifest_generator.scan_migration_patterns()["policies"]

        self.assertEqual(policies, [])



    def test_drop_function_overload_then_create_replays_in_statement_order(self):
        self.write_migration(
            "001_initial.sql",
            "CREATE FUNCTION public.get_my_channels(p_user_id uuid) RETURNS SETOF uuid "
            "LANGUAGE sql AS $ SELECT p_user_id $;\n",
        )
        self.write_migration(
            "002_reconcile.sql",
            "DROP FUNCTION IF EXISTS public.get_my_channels(p_user_id uuid) CASCADE;\n"
            "DROP FUNCTION IF EXISTS public.get_my_channels() CASCADE;\n"
            "CREATE OR REPLACE FUNCTION public.get_my_channels() RETURNS SETOF uuid "
            "LANGUAGE sql AS $ SELECT auth.uid() $;\n",
        )

        _tables, _views, functions, _buckets = self.contract_generator.parse_migrations()

        self.assertEqual(functions["get_my_channels"]["signatures"], [""])
        self.assertEqual(functions["get_my_channels"]["defined_in"], "002_reconcile.sql")


if __name__ == "__main__":
    unittest.main()
