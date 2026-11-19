#!/usr/bin/env python3
"""Regression tests for safe, explicitly non-executable migration inventories."""
from __future__ import annotations

import ast
import re
import unittest
from types import SimpleNamespace
from unittest.mock import Mock
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def load_function(path: str, function_name: str, extra_imports: str = "", injected=None):
    source = (ROOT / path).read_text()
    tree = ast.parse(source)
    node = next(
        item for item in tree.body
        if isinstance(item, (ast.FunctionDef, ast.AsyncFunctionDef))
        and item.name == function_name
    )
    module = ast.Module(body=(ast.parse(extra_imports).body if extra_imports else []) + [node], type_ignores=[])
    namespace = dict(injected or {})
    exec(compile(module, path, "exec"), namespace)
    return namespace[function_name]



def load_assignment(path: str, variable_name: str):
    source = (ROOT / path).read_text()
    tree = ast.parse(source)
    node = next(
        item for item in tree.body
        if isinstance(item, ast.Assign)
        and any(isinstance(target, ast.Name) and target.id == variable_name for target in item.targets)
    )
    namespace = {}
    exec(compile(ast.Module(body=[node], type_ignores=[]), path, "exec"), namespace)
    return namespace[variable_name]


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


    def test_fresh_database_guard_detects_any_public_relation(self):
        run = Mock(return_value=SimpleNamespace(returncode=0, stdout="1
", stderr=""))
        guard = load_function(
            "scripts/check_migration_apply.py",
            "assert_fresh_database",
            "",
            {"subprocess": SimpleNamespace(run=run), "print": lambda *args, **kwargs: None},
        )
        with self.assertRaises(SystemExit):
            guard()
        query = run.call_args.args[0][-1]
        self.assertIn("pg_class", query)
        self.assertIn("relkind IN", query)
        self.assertNotIn("businesses", query)

    def test_fresh_database_guard_allows_empty_public_schema(self):
        run = Mock(return_value=SimpleNamespace(returncode=0, stdout="0
", stderr=""))
        guard = load_function(
            "scripts/check_migration_apply.py",
            "assert_fresh_database",
            "",
            {"subprocess": SimpleNamespace(run=run), "print": lambda *args, **kwargs: None},
        )
        guard()
\n
    def test_security_inventory_does_not_treat_token_text_as_authorization(self):
        classify = load_function(
            "scripts/security_inventory.py", "classify", "",
            {"re": re, "GUARD_PATTERNS": load_assignment("scripts/security_inventory.py", "GUARD_PATTERNS"),
                "PUBLIC_BY_DESIGN": load_assignment("scripts/security_inventory.py", "PUBLIC_BY_DESIGN")},
        )
        result = classify({
            "name": "dangerous_lookup", "params": "p_business_id UUID",
            "body": "INSERT INTO audit_log(token) VALUES (p_token);",
            "tail": "SECURITY DEFINER SET search_path = public",
        })
        self.assertFalse(result["guarded"])
        self.assertIn("BIZID_UNGUARDED", result["flags"])

    def test_security_inventory_does_not_treat_arbitrary_staff_lookup_as_guard(self):
        classify = load_function(
            "scripts/security_inventory.py", "classify", "",
            {"re": re, "GUARD_PATTERNS": load_assignment("scripts/security_inventory.py", "GUARD_PATTERNS"),
                "PUBLIC_BY_DESIGN": load_assignment("scripts/security_inventory.py", "PUBLIC_BY_DESIGN")},
        )
        result = classify({
            "name": "dangerous_staff_lookup",
            "params": "p_business_id UUID, p_staff_id UUID",
            "body": "SELECT * FROM staff WHERE id = p_staff_id;",
            "tail": "SECURITY DEFINER SET search_path = public",
        })
        self.assertFalse(result["guarded"])
        self.assertIn("BIZID_UNGUARDED", result["flags"])


    def test_security_inventory_does_not_treat_uid_capture_as_authorization(self):
        classify = load_function(
            "scripts/security_inventory.py", "classify", "",
            {"re": re, "GUARD_PATTERNS": load_assignment("scripts/security_inventory.py", "GUARD_PATTERNS"),
                "PUBLIC_BY_DESIGN": load_assignment("scripts/security_inventory.py", "PUBLIC_BY_DESIGN")},
        )
        result = classify({
            "name": "uid_capture_only", "params": "p_business_id UUID",
            "body": "v_actor := auth.uid(); INSERT INTO audit_log(actor_id) VALUES (v_actor);",
            "tail": "SECURITY DEFINER SET search_path = public",
        })
        self.assertFalse(result["guarded"])
        self.assertIn("BIZID_UNGUARDED", result["flags"])
\n    def test_security_inventory_accepts_caller_membership_guard(self):
        classify = load_function(
            "scripts/security_inventory.py", "classify", "",
            {"re": re, "GUARD_PATTERNS": load_assignment("scripts/security_inventory.py", "GUARD_PATTERNS"),
                "PUBLIC_BY_DESIGN": load_assignment("scripts/security_inventory.py", "PUBLIC_BY_DESIGN")},
        )
        result = classify({
            "name": "safe_lookup", "params": "p_business_id UUID",
            "body": "IF NOT EXISTS (SELECT 1 FROM get_current_staff() WHERE business_id = p_business_id) THEN RETURN; END IF;",
            "tail": "SECURITY DEFINER SET search_path = public",
        })
        self.assertTrue(result["guarded"])
        self.assertNotIn("BIZID_UNGUARDED", result["flags"])
\n    def test_frontend_priority_is_not_dependency_order(self):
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
