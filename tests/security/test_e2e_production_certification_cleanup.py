#!/usr/bin/env python3
"""Fail-closed tests for disposable production certification identity cleanup."""
from __future__ import annotations

import importlib.util
import unittest
from pathlib import Path
from unittest.mock import patch

SCRIPT = Path(__file__).resolve().parents[2] / "scripts" / "governance" / "production_certification.py"
SPEC = importlib.util.spec_from_file_location("production_certification_cleanup", SCRIPT)
CERT = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
SPEC.loader.exec_module(CERT)


class ProductionCertificationCleanupTests(unittest.TestCase):
    def setUp(self) -> None:
        CERT.SERVICE_KEY = "service-role-test-key"
        CERT.E2E_EMAIL = ""
        CERT.E2E_PASSWORD = ""
        CERT.TEMP_USER_ID = ""
        CERT.TEMP_EMAIL = ""
        CERT.TEMP_ADMIN = False
        CERT.TEMP_USER_PROVISION_UNCERTAIN = False

    def test_ambiguous_create_timeout_retains_email_and_refuses_clean_report(self) -> None:
        with patch.object(CERT.time, "time", return_value=1_700_000_000):
            with patch.object(CERT, "http_probe", return_value=(None, "timeout")):
                result = CERT.ensure_e2e_identity("https://project.supabase.co")

        self.assertEqual(result[0], "")
        self.assertTrue(CERT.TEMP_USER_PROVISION_UNCERTAIN)
        self.assertEqual(CERT.TEMP_EMAIL, "avenize-cert-1700000000@example.com")
        with self.assertRaisesRegex(RuntimeError, "avenize-cert-1700000000@example.com"):
            CERT.cleanup_e2e_identity("https://project.supabase.co")

    def test_success_response_without_user_id_remains_uncertain(self) -> None:
        with patch.object(CERT.time, "time", return_value=1_700_000_001):
            with patch.object(CERT, "http_probe", return_value=(201, "{}")):
                result = CERT.ensure_e2e_identity("https://project.supabase.co")

        self.assertEqual(result[0], "")
        self.assertTrue(CERT.TEMP_USER_PROVISION_UNCERTAIN)
        self.assertEqual(CERT.TEMP_EMAIL, "avenize-cert-1700000001@example.com")
        with self.assertRaisesRegex(RuntimeError, "no user id was returned"):
            CERT.cleanup_e2e_identity("https://project.supabase.co")

    def test_confirmed_client_rejection_clears_uncertain_identity_handle(self) -> None:
        with patch.object(CERT.time, "time", return_value=1_700_000_002):
            with patch.object(CERT, "http_probe", return_value=(400, "rejected")):
                result = CERT.ensure_e2e_identity("https://project.supabase.co")

        self.assertEqual(result[0], "")
        self.assertFalse(CERT.TEMP_USER_PROVISION_UNCERTAIN)
        self.assertEqual(CERT.TEMP_EMAIL, "")
        CERT.cleanup_e2e_identity("https://project.supabase.co")

    def test_cleanup_attempts_user_deletion_even_when_roster_deactivation_fails(self) -> None:
        CERT.TEMP_USER_ID = "temporary-user-id"
        CERT.TEMP_EMAIL = "avenize-cert@example.com"
        CERT.TEMP_ADMIN = True
        with patch.object(CERT, "http_probe", side_effect=[(500, "failed"), (204, "deleted")]) as probe:
            with self.assertRaisesRegex(RuntimeError, "cleanup incomplete"):
                CERT.cleanup_e2e_identity("https://project.supabase.co")

        self.assertEqual(probe.call_count, 2)
        self.assertIn("/rest/v1/rpc/control_plane_set_riverways_admin", probe.call_args_list[0].args[2])
        self.assertEqual(probe.call_args_list[1].args[2], "/auth/v1/admin/users/temporary-user-id")
        self.assertEqual(CERT.TEMP_USER_ID, "temporary-user-id")

    def test_confirmed_cleanup_clears_all_temporary_identity_state(self) -> None:
        CERT.TEMP_USER_ID = "temporary-user-id"
        CERT.TEMP_EMAIL = "avenize-cert@example.com"
        CERT.TEMP_ADMIN = True
        CERT.TEMP_USER_PROVISION_UNCERTAIN = False
        with patch.object(CERT, "http_probe", side_effect=[(200, "deactivated"), (204, "deleted")]) as probe:
            CERT.cleanup_e2e_identity("https://project.supabase.co")

        self.assertEqual(probe.call_count, 2)
        self.assertEqual(CERT.TEMP_USER_ID, "")
        self.assertEqual(CERT.TEMP_EMAIL, "")
        self.assertFalse(CERT.TEMP_ADMIN)
        self.assertFalse(CERT.TEMP_USER_PROVISION_UNCERTAIN)

    def test_missing_service_key_fails_before_any_cleanup_request(self) -> None:
        CERT.TEMP_USER_ID = "temporary-user-id"
        CERT.SERVICE_KEY = ""
        with patch.object(CERT, "http_probe") as probe:
            with self.assertRaisesRegex(RuntimeError, "service-role cleanup credentials are unavailable"):
                CERT.cleanup_e2e_identity("https://project.supabase.co")
        probe.assert_not_called()


if __name__ == "__main__":
    unittest.main()
