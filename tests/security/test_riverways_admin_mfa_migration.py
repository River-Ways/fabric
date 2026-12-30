"""Regression guards for the final effective River Ways admin bridge definition."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
MIGRATION = ROOT / "supabase" / "migrations" / "20261230131500_require_mfa_for_control_plane_admin_activation.sql"
FINAL_GUARD = ROOT / "supabase" / "migrations" / "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_service_role_rpc_claim_guards.sql"


class RiverwaysAdminMfaMigrationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.sql = MIGRATION.read_text(encoding="utf-8").lower()
        cls.final_sql = FINAL_GUARD.read_text(encoding="utf-8").lower()
        marker = "create or replace function public.control_plane_set_riverways_admin("
        start = cls.final_sql.index(marker)
        end = cls.final_sql.index("$;", start) + 3
        cls.final_bridge = cls.final_sql[start:end]
        verify_start = cls.final_sql.index("do $verify$")
        verify_end = cls.final_sql.index("$verify$;", verify_start) + len("$verify$;")
        cls.final_verify = cls.final_sql[verify_start:verify_end]

    def test_migration_uses_timestamped_version(self):
        self.assertTrue(MIGRATION.name[:14].isdigit())

    def test_security_definer_authorizes_signed_caller_role_not_effective_owner(self):
        self.assertIn("security definer", self.sql)
        self.assertIn("auth.jwt() ->> 'role'", self.sql)
        self.assertIn("<> 'service_role'", self.sql)
        self.assertNotIn("current_user <> 'service_role'", self.sql)

    def test_activation_and_reactivation_both_require_mfa(self):
        self.assertIn("values (p_user_id, true, true)", self.sql)
        self.assertIn("mfa_required = true", self.sql)

    def test_final_order_migration_does_not_revert_mfa_requirement(self):
        self.assertIn("values (p_user_id, true, true)", self.final_bridge)
        self.assertIn("mfa_required = true", self.final_bridge)
        self.assertNotIn("values (p_user_id, true, false)", self.final_bridge)
        self.assertIn("require mfa on activation and reactivation", self.final_verify)

    def test_bridge_is_not_executable_by_public_or_customer_roles(self):
        self.assertIn("from public, anon, authenticated", self.sql)
        self.assertIn("to service_role", self.sql)
        self.assertIn("from public, anon, authenticated", self.final_sql)
        self.assertIn("to service_role", self.final_sql)


    def test_database_jwt_claim_fixtures_are_transaction_local(self):
        sql_path = ROOT / "tests" / "database" / "18_service_role_rpc_claim_guards.sql"
        sql = sql_path.read_text(encoding="utf-8")
        import re
        fixtures = re.findall(
            r"PERFORM set_config\\(\\s*'request\\.jwt\\.claims'[\\s\\S]*?\\);",
            sql,
            flags=re.IGNORECASE,
        )
        self.assertTrue(fixtures, "expected JWT claim fixtures in the database regression test")
        for fixture in fixtures:
            self.assertRegex(
                fixture,
                r",\\s*true\\s*\\)\\s*;$",
                "JWT claims must be transaction-local so they cannot leak across pooled sessions",
            )


if __name__ == "__main__":
    unittest.main()
