"""Adversarial controls for classifying guarded missing object references.

These tests are source-only. They do not make network/database calls, change
production, or assert that the upstream discovery scanner is complete.
"""
from __future__ import annotations

import importlib.util
import unittest
from pathlib import Path

MODULE = Path(__file__).resolve().parents[1] / "scripts" / "check_runtime_dependency_findings.py"
spec = importlib.util.spec_from_file_location("runtime_dependencies", MODULE)
assert spec is not None and spec.loader is not None
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)

BASE = """CREATE OR REPLACE FUNCTION public.riverways_security_center() RETURNS jsonb
LANGUAGE plpgsql AS $function$
BEGIN
  IF NOT public.is_riverways_admin() THEN RETURN '{}'::jsonb; END IF;
  IF to_regclass('public.security_audit_log') IS NOT NULL THEN
    EXECUTE 'SELECT count(*) FROM public.security_audit_log' INTO v_count;
    EXECUTE 'SELECT count(*) FROM public.security_audit_log WHERE success=false' INTO v_fail;
  END IF;
  RETURN '{}'::jsonb;
END $function$;"""


def finding(source: str, ref: str = "public.security_audit_log",
            kind: str = "relation") -> dict:
    return {
        "caller": "public.example()", "reference": ref, "kind": kind,
        "exists": False, "functiondef": source,
    }


class RuntimeDependencyClassification(unittest.TestCase):
    def status(self, src: str, ref: str = "public.security_audit_log",
               kind: str = "relation") -> str:
        return module.classify(finding(src, ref, kind))[0]

    def test_guarded_dynamic_sql_degrades(self):
        self.assertEqual(self.status(BASE), "GUARDED_DEGRADED")

    def test_guard_then_unprotected_read_blocks(self):
        self.assertEqual(self.status(
            BASE.replace("RETURN '{}'::jsonb;\nEND $function$;",
                         "SELECT count(*) FROM public.security_audit_log;\n"
                         "RETURN '{}'::jsonb;\nEND $function$;")), "BLOCK")

    def test_guard_on_wrong_relation_blocks(self):
        self.assertEqual(self.status(
            BASE.replace("to_regclass('public.security_audit_log')",
                         "to_regclass('public.staff')")), "BLOCK")

    def test_else_arm_is_not_guarded(self):
        self.assertEqual(self.status(BASE.replace(
            "  END IF;\n  RETURN",
            "  ELSE SELECT count(*) FROM public.security_audit_log;\n  END IF;\n  RETURN"
        )), "BLOCK")

    def test_commented_guard_blocks(self):
        self.assertEqual(self.status(
            "-- IF to_regclass('public.security_audit_log') IS NOT NULL THEN\n"
            "BEGIN INSERT INTO public.security_audit_log(x) VALUES(1); END;"
        ), "BLOCK")

    def test_exception_is_not_an_exemption(self):
        self.assertEqual(self.status(
            "BEGIN SELECT * FROM public.security_audit_log; "
            "EXCEPTION WHEN undefined_table THEN NULL; END;"
        ), "BLOCK")

    def test_portal_app_config_fails(self):
        self.assertEqual(self.status(
            "SELECT value FROM public.app_config WHERE key='portal_base_url'",
            "public.app_config"
        ), "BLOCK")

    def test_customer_branch_fails(self):
        self.assertEqual(self.status(
            "IF kind='customer' THEN SELECT id FROM public.customers; END IF;",
            "public.customers"
        ), "BLOCK")

    def test_missing_builder_function_fails(self):
        self.assertEqual(self.status(
            "SELECT * FROM public.usage_cross_business_adoption()",
            "public.usage_cross_business_adoption", "function"
        ), "BLOCK")

    def test_insert_column_list_is_relation(self):
        self.assertEqual(self.status(
            "INSERT INTO public.staff(id,user_id) VALUES (v_id,v_user)",
            "public.staff"
        ), "BLOCK")

    def test_function_with_argument(self):
        self.assertEqual(self.status(
            "SELECT * FROM public.feature_activation(v_business)",
            "public.feature_activation", "function"
        ), "BLOCK")

    def test_partial_function_name_not_accepted(self):
        self.assertEqual(self.status(
            "SELECT * FROM public.get_current_staff()",
            "public.get_current_staf", "function"
        ), "REVIEW")

    def test_dynamic_identifier_needs_review(self):
        self.assertEqual(self.status(
            "EXECUTE format('SELECT * FROM %I', table_name)",
            "public.security_audit_log"
        ), "REVIEW")

    def test_missing_source_blocks(self):
        self.assertEqual(module.classify({
            "caller": "x", "reference": "public.security_audit_log",
            "kind": "relation", "exists": False
        })[0], "BLOCK")

    def test_wrong_project_must_be_refused_by_entrypoint(self):
        self.assertEqual(module.PROJECT, "kgsgqvatyleetyquffya")


if __name__ == "__main__":
    unittest.main()
