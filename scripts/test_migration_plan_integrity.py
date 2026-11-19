#!/usr/bin/env python3
"""Regression tests for safe, explicitly non-executable migration inventories."""
from __future__ import annotations

import ast
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def load_function(path: str, function_name: str, extra_imports: str = ""):
    source = (ROOT / path).read_text()
    tree = ast.parse(source)
    node = next(
        item for item in tree.body
        if isinstance(item, (ast.FunctionDef, ast.AsyncFunctionDef))
        and item.name == function_name
    )
    module = ast.Module(body=([ast.parse(extra_imports).body] if extra_imports else []) + [node], type_ignores=[])
    namespace = {}
    exec(compile(module, path, "exec"), namespace)
    return namespace[function_name]


class MigrationPlanIntegrityTests(unittest.TestCase):
    def test_timestamp_order_is_numeric_not_lexicographic(self):
        parse_order = load_function(
            "scripts/governance/ordered_migrations.py", "parse_order", "import re"
        )
        names = [
            "20260824171000_unified_business_search.sql",
            "20260824170000_cost_governor.sql",
            "zz_live_schema_reconcile.sql",
        ]
        self.assertEqual(sorted(names, key=parse_order), [
            "20260824170000_cost_governor.sql",
            "20260824171000_unified_business_search.sql",
            "zz_live_schema_reconcile.sql",
        ])

    def test_same_timestamp_has_deterministic_filename_tiebreak(self):
        parse_order = load_function(
            "scripts/governance/ordered_migrations.py", "parse_order", "import re"
        )
        names = ["20260824170000_z.sql", "20260824170000_a.sql"]
        self.assertEqual(sorted(names, key=parse_order), sorted(names))

    def test_legacy_migrations_sort_after_timestamped_migrations(self):
        parse_order = load_function(
            "scripts/governance/ordered_migrations.py", "parse_order", "import re"
        )
        self.assertLess(parse_order("20260824170000_a.sql"), parse_order("001_legacy.sql"))

    def test_frontend_priority_is_not_dependency_order(self):
        prioritize = load_function(
            "scripts/governance/classify_missing.py", "prioritize_missing_objects"
        )
        objects = [
            {"name": "z_parent", "frontend_referenced": False},
            {"name": "a_child", "frontend_referenced": True},
        ]
        result = prioritize(objects)
        self.assertEqual([item["name"] for item in result], ["a_child", "z_parent"])
        # The function is deliberately named and documented as prioritisation,
        # not dependency resolution. It must not mutate the source objects.
        self.assertEqual(objects[0]["name"], "z_parent")


if __name__ == "__main__":
    unittest.main()
