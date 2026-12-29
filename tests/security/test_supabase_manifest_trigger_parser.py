#!/usr/bin/env python3
"""Regression tests for trigger DDL manifest parsing."""
from __future__ import annotations

import importlib.util
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[2] / "scripts" / "generate_supabase_manifests.py"
SPEC = importlib.util.spec_from_file_location("generate_supabase_manifests", SCRIPT)
GENERATOR = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
SPEC.loader.exec_module(GENERATOR)


class TriggerManifestParserTests(unittest.TestCase):
    def test_update_of_trigger_survives_drop_and_recreate(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            migrations = Path(tmp)
            (migrations / "001_initial.sql").write_text(
                "CREATE TRIGGER evt_inventory_low AFTER INSERT OR UPDATE ON products "
                "FOR EACH ROW EXECUTE FUNCTION emit_inventory_low();\n",
                encoding="utf-8",
            )
            (migrations / "002_repair.sql").write_text(
                "DROP TRIGGER IF EXISTS evt_inventory_low ON products;\n"
                "CREATE TRIGGER evt_inventory_low AFTER INSERT OR UPDATE OF stock, low_stock_threshold ON products "
                "FOR EACH ROW EXECUTE FUNCTION emit_inventory_low();\n",
                encoding="utf-8",
            )

            original = GENERATOR.MIGRATIONS
            try:
                GENERATOR.MIGRATIONS = migrations
                result = GENERATOR.scan_migration_patterns()
            finally:
                GENERATOR.MIGRATIONS = original

        matches = [
            trigger for trigger in result["triggers"]
            if trigger["table"] == "products" and trigger["trigger"] == "evt_inventory_low"
        ]
        self.assertEqual(
            matches,
            [{"table": "products", "trigger": "evt_inventory_low", "defined_in": "002_repair.sql"}],
        )


if __name__ == "__main__":
    unittest.main()
