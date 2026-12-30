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
