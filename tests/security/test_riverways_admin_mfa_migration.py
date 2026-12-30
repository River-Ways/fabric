"""Source-level regression guards for River Ways control-plane admin MFA."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
MIGRATION = ROOT / "supabase" / "migrations" / "20261230131500_require_mfa_for_control_plane_admin_activation.sql"


class RiverwaysAdminMfaMigrationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.sql = MIGRATION.read_text(encoding="utf-8").lower()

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

    def test_bridge_is_not_executable_by_public_or_customer_roles(self):
        self.assertIn("from public, anon, authenticated", self.sql)
        self.assertIn("to service_role", self.sql)


if __name__ == "__main__":
    unittest.main()
