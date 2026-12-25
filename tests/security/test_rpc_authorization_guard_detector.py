import runpy
from pathlib import Path
from unittest import TestCase, main

SCRIPT = Path(__file__).resolve().parents[2] / "scripts" / "check_rpc_authorization.py"
GUARD_RE = runpy.run_path(str(SCRIPT))["GUARD_RE"]


class RpcAuthorizationGuardDetectorTests(TestCase):
    def test_audit_actor_lookup_is_not_authorization(self):
        body = """
        UPDATE time_off_requests
        SET status = 'approved',
            approved_by = (SELECT id FROM staff WHERE user_id = auth.uid())
        WHERE id = p_request_id;
        """
        self.assertIsNone(GUARD_RE.search(body))

    def test_incident_audit_actor_lookup_is_not_authorization(self):
        body = """
        UPDATE incidents
        SET acknowledged_by = (SELECT id FROM staff WHERE user_id = auth.uid())
        WHERE id = p_incident_id;
        """
        self.assertIsNone(GUARD_RE.search(body))

    def test_explicit_caller_identity_rejection_is_authorization(self):
        body = """
        IF auth.uid() IS DISTINCT FROM p_user_id THEN
          RAISE EXCEPTION 'not authorized';
        END IF;
        """
        self.assertIsNotNone(GUARD_RE.search(body))

    def test_tenant_membership_rejection_is_authorization(self):
        body = """
        IF NOT EXISTS (
          SELECT 1 FROM staff s
          WHERE s.user_id = auth.uid()
            AND s.business_id = p_business_id
        ) THEN
          RAISE EXCEPTION 'not authorized';
        END IF;
        """
        self.assertIsNotNone(GUARD_RE.search(body))

    def test_canonical_staff_helper_is_authorization(self):
        body = "v_staff := get_current_staff();"
        self.assertIsNotNone(GUARD_RE.search(body))


    def test_pre_auth_bearer_token_and_expiry_is_authorization(self):
        body = """
        UPDATE portal_invitations
        SET status = 'accepted'
        WHERE token = p_token
          AND status = 'pending'
          AND expires_at > now();
        """
        self.assertIsNotNone(GUARD_RE.search(body))

    def test_pre_auth_token_without_expiry_is_not_authorization(self):
        body = """
        UPDATE portal_invitations
        SET status = 'accepted'
        WHERE token = p_token
          AND status = 'pending';
        """
        self.assertIsNone(GUARD_RE.search(body))


if __name__ == "__main__":
    main()
