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


    def test_signing_token_requires_live_expiry(self):
        body = """
        WHERE s.signing_token = p_token
          AND (v_request.expires_at IS NULL OR v_request.expires_at > now())
        """
        self.assertIsNotNone(GUARD_RE.search(body))

    def test_guest_token_requires_guest_expiry(self):
        body = """
        WHERE p.guest_token = p_guest_token
          AND p.guest_token_expires_at > now()
        """
        self.assertIsNotNone(GUARD_RE.search(body))

    def test_api_key_verification_hashes_and_checks_key_state(self):
        body = """
        v_hash := encode(digest(p_raw_key, 'sha256'), 'hex');
        SELECT id INTO v_row FROM api_keys WHERE key_hash = v_hash;
        IF NOT FOUND OR v_row.is_active = false
           OR v_row.needs_rotation = true
           OR (v_row.expires_at IS NOT NULL AND v_row.expires_at < NOW()) THEN
          RETURN;
        END IF;
        """
        self.assertIsNotNone(GUARD_RE.search(body))

    def test_own_account_mutation_binds_user_id_to_auth_uid(self):
        body = """
        v_user_id := auth.uid();
        IF v_user_id IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
        UPDATE account_deletion_requests SET status = 'cancelled'
        WHERE user_id = v_user_id;
        """
        self.assertIsNotNone(GUARD_RE.search(body))

    def test_service_role_guard_is_recognized(self):
        body = """
        IF auth.role() IS DISTINCT FROM 'service_role' THEN
          RAISE EXCEPTION 'service_role required';
        END IF;
        """
        self.assertIsNotNone(GUARD_RE.search(body))

    def test_postgres_cron_session_guard_is_recognized(self):
        body = """
        IF session_user <> 'postgres' THEN
          RAISE EXCEPTION 'postgres only';
        END IF;
        """
        self.assertIsNotNone(GUARD_RE.search(body))


if __name__ == "__main__":
    main()
