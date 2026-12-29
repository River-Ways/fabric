"""Regression tests for schema-qualified objects in canonical Supabase manifests."""
from __future__ import annotations

import importlib.util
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
    def test_contract_parser_preserves_platform_schema_and_security_classification(self):
        tables, _, _, _ = CONTRACT.parse_migrations()
        self.assertIn("platform.riverways_admins", tables)
        self.assertNotIn("platform", tables)
        self.assertTrue(CONTRACT.is_security_sensitive(
            "platform.riverways_admins", "table", ""
        ))

    def test_index_manifest_preserves_platform_schema(self):
        patterns = MANIFESTS.scan_migration_patterns()
        index = next(
            item for item in patterns["indexes"]
            if item["index"] == "riverways_admins_user_id_uidx"
        )
        self.assertEqual(index["table"], "platform.riverways_admins")

    def test_non_public_schema_is_not_probed_through_postgrest(self):
        with patch.object(VERIFIER, "request") as request:
            self.assertIsNone(VERIFIER.table_exists(
                "https://example.invalid", "platform.riverways_admins", "not-a-real-key"
            ))
            request.assert_not_called()


if __name__ == "__main__":
    unittest.main()
