"""Regression tests for fail-closed AAL2 governance certification."""
import base64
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


def auth_token(**claims):
    payload = base64.urlsafe_b64encode(json.dumps(claims).encode()).decode().rstrip("=")
    return "header." + payload + ".signature"


class ProductionCertificationMfaTests(unittest.TestCase):
    def test_totp_matches_rfc6238_sha1_six_digit_vector(self):
        secret = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"
        self.assertEqual(CERT.totp_code(secret, at=59), "287082")

    def test_totp_secret_whitespace_is_normalized(self):
        secret = "GEZD GNBV GY3T QOJQ GEZD GNBV GY3T QOJQ"
        self.assertEqual(CERT.totp_code(secret, at=59), "287082")

    def test_jwt_claim_reader_fails_closed_on_malformed_tokens(self):
        for token in ("", "not-a-jwt", "a.@@@.c", "a." + base64.urlsafe_b64encode(b"[]").decode().rstrip("=") + ".c"):
            with self.subTest(token=token):
                self.assertEqual(CERT.jwt_claims_without_verification(token), {})
        self.assertEqual(CERT.jwt_claims_without_verification(auth_token(sub="user-1")), {"sub": "user-1"})

    @patch.object(CERT, "http_probe")
    @patch.object(CERT, "totp_code", return_value="287082")
    def test_totp_returns_only_same_subject_aal2_session(self, totp, probe):
        probe.side_effect = [
            (200, json.dumps({"id": "challenge-1"})),
            (200, json.dumps({"access_token": auth_token(sub="user-1", aal="aal2")})),
        ]
        token, status = CERT.verify_totp_factor(
            "https://project.supabase.co", "publishable-key",
            auth_token(sub="user-1", aal="aal1"), "factor-1",
            "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ",
        )
        self.assertEqual(token, auth_token(sub="user-1", aal="aal2"))
        self.assertEqual(status, "verified TOTP (server-issued aal2 session)")
        self.assertEqual(probe.call_count, 2)
        self.assertIn("/factors/factor-1/challenge", probe.call_args_list[0].args[2])
        self.assertIn("/factors/factor-1/verify", probe.call_args_list[1].args[2])
        verify_payload = json.loads(probe.call_args_list[1].args[4])
        self.assertEqual(verify_payload, {"challenge_id": "challenge-1", "code": "287082"})
        totp.assert_called_once()

    def _assert_rejected_elevated_token(self, elevated_token, original_token, expected_message):
        with patch.object(CERT, "http_probe", side_effect=[
            (200, json.dumps({"id": "challenge-1"})),
            (200, json.dumps({"access_token": elevated_token})),
        ]) as probe, patch.object(CERT, "totp_code", return_value="287082"):
            token, status = CERT.verify_totp_factor(
                "https://project.supabase.co", "publishable-key",
                original_token, "factor-1", "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ",
            )
        self.assertEqual(token, "")
        self.assertEqual(status, expected_message)
        self.assertEqual(probe.call_count, 2)

    def test_rejects_aal1_session_after_totp_verification(self):
        self._assert_rejected_elevated_token(
            auth_token(sub="user-1", aal="aal1"), auth_token(sub="user-1", aal="aal1"),
            "MFA verification did not return a session asserting aal2",
        )

    def test_rejects_subject_mismatch_after_totp_verification(self):
        self._assert_rejected_elevated_token(
            auth_token(sub="other-user", aal="aal2"), auth_token(sub="user-1", aal="aal1"),
            "MFA verification returned a session for an unexpected subject",
        )

    def test_rejects_missing_original_subject(self):
        self._assert_rejected_elevated_token(
            auth_token(sub="user-1", aal="aal2"), "not-a-jwt",
            "pre-MFA session has no verifiable subject",
        )

    def test_malformed_challenge_responses_fail_before_totp_or_verification(self):
        for body in ("not-json", "[]", "{}", json.dumps({"id": 42})):
            with self.subTest(body=body), patch.object(CERT, "http_probe", return_value=(200, body)) as probe, patch.object(CERT, "totp_code") as totp:
                token, status = CERT.verify_totp_factor(
                    "https://project.supabase.co", "publishable-key",
                    auth_token(sub="user-1", aal="aal1"), "factor-1",
                    "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ",
                )
                self.assertEqual(token, "")
                self.assertEqual(status, "MFA challenge returned no challenge id")
                self.assertEqual(probe.call_count, 1)
                totp.assert_not_called()

    def test_invalid_totp_secret_fails_before_verify_request(self):
        with patch.object(CERT, "http_probe", return_value=(200, json.dumps({"id": "challenge-1"}))) as probe, patch.object(CERT, "totp_code", side_effect=ValueError("bad secret")):
            token, status = CERT.verify_totp_factor(
                "https://project.supabase.co", "publishable-key",
                auth_token(sub="user-1", aal="aal1"), "factor-1", "invalid",
            )
        self.assertEqual(token, "")
        self.assertEqual(status, "MFA TOTP secret is invalid")
        self.assertEqual(probe.call_count, 1)

    def test_malformed_verification_responses_fail_closed(self):
        for body in ("not-json", "[]", "{}", json.dumps({"access_token": 42})):
            with self.subTest(body=body), patch.object(CERT, "http_probe", side_effect=[
                (200, json.dumps({"id": "challenge-1"})), (200, body),
            ]):
                token, status = CERT.verify_totp_factor(
                    "https://project.supabase.co", "publishable-key",
                    auth_token(sub="user-1", aal="aal1"), "factor-1",
                    "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ",
                )
                self.assertEqual(token, "")
                self.assertEqual(status, "MFA verification returned no elevated session")

    def test_non_successful_challenge_and_verify_are_rejected(self):
        with patch.object(CERT, "http_probe", return_value=(403, "denied")) as probe:
            token, status = CERT.verify_totp_factor(
                "https://project.supabase.co", "publishable-key",
                auth_token(sub="user-1", aal="aal1"), "factor-1",
                "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ",
            )
        self.assertEqual(token, "")
        self.assertEqual(status, "MFA challenge failed (HTTP 403)")
        self.assertEqual(probe.call_count, 1)

        with patch.object(CERT, "http_probe", side_effect=[
            (200, json.dumps({"id": "challenge-1"})), (401, "denied"),
        ]) as probe:
            token, status = CERT.verify_totp_factor(
                "https://project.supabase.co", "publishable-key",
                auth_token(sub="user-1", aal="aal1"), "factor-1",
                "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ",
            )
        self.assertEqual(token, "")
        self.assertEqual(status, "MFA verification failed (HTTP 401)")
        self.assertEqual(probe.call_count, 2)


if __name__ == "__main__":
    unittest.main()
