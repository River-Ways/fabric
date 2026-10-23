"""Production-preserving authorization closure tests; source-only, no database.

DB behavior and tenant isolation are separately exercised by
tests/database/32_tenant_rpc_authorization.sql against a disposable PG17 clone.
These tests reject missing-JWT bypasses and accidental executable SQL RPCs.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
MIGRATION = ROOT / "supabase/migrations/zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql"

SQL_RPCS = (
    "company_tree(uuid,uuid)",
    "has_open_recommendation(uuid,text,uuid)",
    "intelligence_capacity(uuid)",
    "intelligence_process_bottlenecks(uuid)",
    "intelligence_risk_anomalies(uuid)",
    "recommendation_effectiveness(uuid)",
    "recursive_neighbors(uuid,text,uuid,integer)",
    "resolve_canonical(uuid,text)",
)


def stripped(sql: str) -> str:
    return re.sub(r"--[^\n]*", "", sql)


def validate(sql: str) -> list[str]:
    issues = []
    code = stripped(sql)
    fn = code.split(
        "CREATE OR REPLACE FUNCTION public.assert_business_access(p_business_id uuid)",
        1,
    )
    if len(fn) != 2:
        return ["missing strict membership helper definition"]
    helper = fn[1].split("REVOKE ALL ON FUNCTION public.assert_business_access", 1)[0]
    for required in (
        "SECURITY DEFINER",
        "SET search_path = ''",
        "auth.uid()",
        "IF v_actor IS NULL",
        "s.user_id = v_actor",
        "s.business_id = p_business_id",
        "s.is_active IS TRUE",
        "ERRCODE = '42501'",
    ):
        if required not in helper:
            issues.append("missing strict helper predicate: " + required)
    if "is_business_member(" in helper or "has_business_role(" in helper:
        issues.append("helper must not depend on broadened/missing role functions")
    if not re.search(
        r"REVOKE ALL ON FUNCTION public\.assert_business_access\(uuid\) "
        r"FROM PUBLIC, anon, authenticated", code,
    ):
        issues.append("direct browser execution of private helper not revoked")

    if "-- C2." not in sql or "-- D. Assert" not in sql:
        issues.append("separate revoke/verification sections required")
        return issues
    revoker = stripped(sql.split("-- C2.", 1)[1].split("-- D. Assert", 1)[0])
    verification = stripped(sql.split("-- D. Assert", 1)[1])
    for sig in SQL_RPCS:
        name = "'public." + sig + "'"
        if name not in revoker:
            issues.append("unguarded SQL RPC not revoked: " + sig)
        if name not in verification:
            issues.append("unguarded SQL RPC not asserted: " + sig)
    for required in (
        "REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC, anon, authenticated",
        "SQL-language tenant RPC remains browser-executable",
    ):
        if required not in code:
            issues.append("missing RPC fail-closed control: " + required)
    return issues


class StrictTenantBoundary(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.sql = MIGRATION.read_text()

    def test_reviewed_closure_enforces_live_boundary(self):
        self.assertEqual(validate(self.sql), [])

    def test_test_adapter_uses_valid_dollar_quote_delimiters(self):
        fixture = (ROOT / "tests/database/32_tenant_rpc_authorization.sql").read_text()
        adapter = fixture.split(
            "CREATE OR REPLACE FUNCTION tests.call_business_access_as_definer(", 1
        )[1].split("GRANT USAGE ON SCHEMA tests", 1)[0]
        self.assertIn("\nAS $$\nBEGIN\n", adapter)
        self.assertIn("\nEND $$;", adapter)

    def test_missing_active_staff_predicate_fails(self):
        self.assertTrue(validate(self.sql.replace("s.is_active IS TRUE", "TRUE", 1)))

    def test_missing_jwt_denial_fails(self):
        self.assertTrue(validate(self.sql.replace("IF v_actor IS NULL", "IF FALSE", 1)))

    def test_deleted_rpc_revoke_fails(self):
        self.assertTrue(validate(self.sql.replace(
            "'public.company_tree(uuid,uuid)',", "", 1)))

    def test_deleted_assertion_fails(self):
        # Last occurrence is the verification list, not the revoke list.
        a = "'public.recursive_neighbors(uuid,text,uuid,integer)',"
        start = self.sql.rfind(a)
        self.assertGreater(start, 0)
        broken = self.sql[:start] + self.sql[start:].replace(a, "", 1)
        self.assertTrue(validate(broken))


if __name__ == "__main__":
    unittest.main()
