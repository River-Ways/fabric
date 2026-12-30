""""Regression tests for the AAL2 path used by live governance certification."""
import importlib.util
import json
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
MODULE_PATH = ROOT / "scripts" / "governance" / "production_certification.py"
SPEC = importlib.util.spec_from_file_location("production_certification", MODULE_PATH)
CERT = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
SPEC.loader.exec_module(CERT)


class ProductionCertificationMfaTests(unittest.TestCase):
    def test_totp_matches_rfc6238_sha1_six_digit_vector(self):
        # RFC 6238 Appendix B: ASCII "12345678901234567890", T=59.
        secret = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"
        self.assertEqual(CERT.totp_code(secret, at=59), "287082")

    def test_totp_secret_whitespace_is_normalized(self):
        # Same RFC test secret, deliberately split with whitespace.
        secret = "GEZD GNBV GY3T QOJQ GEZD GNBV GY3T QOJQ"
        self.assertEqual(CERT.totp_code(secret, at=59), "287082")


    @patch.object(CERT, "http_probe")
    @patch.object(CERT, "SERVICE_KEY", "service-role-key")
    @patch.object(CERT, "TEMP_USER_ID", "disposable-user")
    @patch.object(CERT, "TEMP_EMAIL", "avenize-cert@example.com")
    @patch.object(CERT, "TEMP_ADMIN", True)
    def test_cleanup_deactivates_operator_and_deletes_disposable_user(self, probe):
        probe.side_effect = [(200, ""), (200, "")]
        errors = CERT.cleanup_e2e_identity("https://project.supabase.co")
        self.assertEqual(errors, [])
        self.assertEqual(probe.call_count, 2)
        self.assertIn("control_plane_set_riverways_admin", probe.call_args_list[0].args[2])
        self.assertIn("/auth/v1/admin/users/disposable-user", probe.call_args_list[1].args[2])

    @patch.object(CERT, "http_probe")
    @patch.object(CERT, "SERVICE_KEY", "service-role-key")
    @patch.object(CERT, "TEMP_USER_ID", "disposable-user")
    @patch.object(CERT, "TEMP_EMAIL", "avenize-cert@example.com")
    @patch.object(CERT, "TEMP_ADMIN", True)
    def test_cleanup_retries_roster_deactivation_after_user_delete(self, probe):
        probe.side_effect = [(500, "temporary failure"), (200, "deleted"), (200, "")]
        errors = CERT.cleanup_e2e_identity("https://project.supabase.co")
        self.assertEqual(errors, [])
        self.assertEqual(probe.call_count, 3)
        self.assertIn("/auth/v1/admin/users/disposable-user", probe.call_args_list[1].args[2])
        self.assertIn("control_plane_set_riverways_admin", probe.call_args_list[2].args[2])

    @patch.object(CERT, "http_probe")
    @patch.object(CERT, "SERVICE_KEY", "service-role-key")
    @patch.object(CERT, "TEMP_USER_ID", "disposable-user")
    @patch.object(CERT, "TEMP_EMAIL", "avenize-cert@example.com")
    @patch.object(CERT, "TEMP_ADMIN", True)
    def test_cleanup_failure_is_reported_instead_of_silently_ignored(self, probe):
        probe.side_effect = [(500, "failure"), (500, "failure"), (500, "failure")]
        errors = CERT.cleanup_e2e_identity("https://project.supabase.co")
        self.assertEqual(len(errors), 1)
        self.assertIn("not confirmed deactivated", errors[0])

    @patch.object(CERT, "totp_code", return_value="287082")
    @patch.object(CERT, "http_probe")
    def test_totp_challenge_and_verify_returns_only_elevated_session(self, probe, totp):
        probe.side_effect = [
            (200, json.dumps({"id": "challenge-1"})),
            (200, json.dumps({"access_token": "aal2-session"})),
        ]
        token, status = CERT.verify_totp_factor(
            "https://project.supabase.co", "publishable-key", "aal1-session",
            "factor-1", "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ",
        )
        self.assertEqual(token, "aal2-session")
        self.assertEqual(status, "verified TOTP (aal2)")
        self.assertEqual(probe.call_count, 2)
        self.assertIn("/factors/factor-1/challenge", probe.call_args_list[0].args[2])
        self.assertIn("/factors/factor-1/verify", probe.call_args_list[1].args[2])
        verify_payload = json.loads(probe.call_args_list[1].args[4])
        self.assertEqual(verify_payload["challenge_id"], "challenge-1")
        self.assertEqual(verify_payload["code"], "287082")
        totp.assert_called_once_with("GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ")


if __name__ == "__main__":
    unittest.main()
