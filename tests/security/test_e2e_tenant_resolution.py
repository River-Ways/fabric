import unittest

from scripts.resolve_e2e_tenant import resolve_active_business_id


class E2ETenantResolutionTests(unittest.TestCase):
    def test_one_active_business_resolves(self):
        rows = [
            {"user_id": "u1", "business_id": "b1", "active": True},
            {"user_id": "u1", "business_id": "b1", "is_active": True},
        ]
        self.assertEqual(resolve_active_business_id(rows, "u1"), "OK:b1")

    def test_multiple_active_businesses_are_rejected(self):
        rows = [
            {"user_id": "u1", "business_id": "b1", "active": True},
            {"user_id": "u1", "business_id": "b2", "active": True},
        ]
        self.assertEqual(resolve_active_business_id(rows, "u1"), "AMBIGUOUS")

    def test_inactive_and_other_users_do_not_resolve(self):
        rows = [
            {"user_id": "u1", "business_id": "b1", "active": False},
            {"user_id": "u2", "business_id": "b2", "active": True},
        ]
        self.assertEqual(resolve_active_business_id(rows, "u1"), "NONE")

    def test_missing_or_malformed_membership_payload_is_invalid(self):
        self.assertEqual(resolve_active_business_id({}, "u1"), "INVALID")
        self.assertEqual(resolve_active_business_id(None, "u1"), "INVALID")
        self.assertEqual(resolve_active_business_id([], ""), "INVALID")


if __name__ == "__main__":
    unittest.main()
