import unittest
from pathlib import Path


class E2ECleanupSafetyTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.script = Path("scripts/e2e-production.sh").read_text(encoding="utf-8")

    def test_onboarding_business_id_is_extracted_from_canonical_rpc_shape(self):
        self.assertIn("r.get('p_business_id') or r.get('business_id')", self.script)
        self.assertIn('ONBOARD_ATTEMPTED=1', self.script)

    def test_unknown_business_id_holds_disposable_user_for_recovery(self):
        self.assertIn('elif [ "$ONBOARD_ATTEMPTED" = "1" ]; then', self.script)
        self.assertIn('cleanup_failed=1', self.script)
        self.assertIn('delete_user=0', self.script)
        self.assertIn('disposable user %s retained because business cleanup is not verified', self.script)

    def test_business_delete_failure_prevents_user_delete(self):
        business_delete = self.script.index('-X DELETE "$BASE/rest/v1/businesses?')
        business_failure = self.script.index('disposable business deletion returned HTTP')
        user_delete_gate = self.script.index('if [ "$delete_user" = "1" ]; then')
        user_delete = self.script.index('-X DELETE "$BASE/auth/v1/admin/users/$DISPOSABLE_USER"')
        self.assertLess(business_delete, business_failure)
        self.assertLess(business_failure, user_delete_gate)
        self.assertLess(user_delete_gate, user_delete)
        self.assertIn('cleanup_failed=1; delete_user=0', self.script)

    def test_user_delete_is_not_unconditional(self):
        gate = self.script.index('if [ "$delete_user" = "1" ]; then')
        delete = self.script.index('-X DELETE "$BASE/auth/v1/admin/users/$DISPOSABLE_USER"')
        hold = self.script.index('else\n        printf \'CLEANUP HOLD:', gate)
        self.assertLess(gate, delete)
        self.assertLess(delete, hold)


if __name__ == "__main__":
    unittest.main()
