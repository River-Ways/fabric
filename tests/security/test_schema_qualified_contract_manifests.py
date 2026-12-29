"""Regression tests for schema-qualified objects in canonical Supabase manifests."""
from __future__ import annotations

import importlib.util
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]


def load_script(name: str):
    path = ROOT / "scripts" / f"{name}.py"
    spec = importlib.util.spec_from_file_location(name, path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"cannot load {path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


CONTRACT = load_script("generate_contract_manifest")
MANIFESTS = load_script("generate_supabase_manifests")
VERIFIER = load_script("verify_production_contract")


class SchemaQualifiedManifestTests(unittest.TestCase):
    def test_contract_parser_preserves_non_public_schema_qualification(self):
        match = CONTRACT.RE_TABLE.search(
            "CREATE TABLE IF NOT EXISTS platform.riverways_admins (user_id uuid)"
        )
        self.assertIsNotNone(match)
        self.assertEqual(match.group("schema"), "platform")
        self.assertEqual(match.group("name"), "riverways_admins")
        self.assertTrue(CONTRACT.is_security_sensitive(
            "platform.riverways_admins", "table", ""
        ))

    def test_index_manifest_parser_preserves_non_public_schema(self):
        match = MANIFESTS.RE_INDEX.search(
            "CREATE UNIQUE INDEX IF NOT EXISTS riverways_admins_user_id_uidx "
            "ON platform.riverways_admins (user_id)"
        )
        self.assertIsNotNone(match)
        self.assertEqual(
            MANIFESTS.qualified_table(match.group("schema"), match.group("table")),
            "platform.riverways_admins",
        )

    def test_trigger_manifest_replays_update_of_and_drop_recreate_in_source_order(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "001_triggers.sql").write_text(
                """
                CREATE TRIGGER trg_update_columns
                  AFTER UPDATE OF first_name, last_name OR INSERT
                  ON public.contacts
                  FOR EACH ROW EXECUTE FUNCTION public.sync_contact_name();

                DROP TRIGGER IF EXISTS trg_update_columns ON public.contacts;
                CREATE TRIGGER trg_update_columns
                  BEFORE UPDATE OF status ON public.contacts
                  FOR EACH ROW EXECUTE FUNCTION public.sync_contact_name();

                CREATE TRIGGER trg_platform_guard
                  BEFORE UPDATE OF active ON platform.riverways_admins
                  FOR EACH ROW EXECUTE FUNCTION public.guard_admin();
                """,
                encoding="utf-8",
            )
            with patch.object(MANIFESTS, "MIGRATIONS", root):
                triggers = MANIFESTS.scan_migration_patterns()["triggers"]

        by_name = {item["trigger"]: item for item in triggers}
        self.assertEqual(by_name["trg_update_columns"]["table"], "contacts")
        self.assertEqual(by_name["trg_update_columns"]["defined_in"], "001_triggers.sql")
        self.assertEqual(by_name["trg_platform_guard"]["table"], "platform.riverways_admins")
        self.assertEqual(len(triggers), 2)

    def test_non_public_schema_is_not_probed_through_postgrest(self):
        with patch.object(VERIFIER, "request") as request:
            self.assertIsNone(VERIFIER.table_exists(
                "https://example.invalid", "platform.riverways_admins", "not-a-real-key"
            ))
            request.assert_not_called()


if __name__ == "__main__":
    unittest.main()
