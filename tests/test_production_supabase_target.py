from __future__ import annotations

import os
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
sys.path.insert(0, str(ROOT / "scripts" / "governance"))

from production_supabase_target import (  # noqa: E402
    PRODUCTION_SUPABASE_URL,
    ProductionTargetError,
    validate_production_supabase_url,
)
import verify_production_columns  # noqa: E402
import verify_production_contract  # noqa: E402
import production_certification  # noqa: E402


class ProductionSupabaseTargetTests(unittest.TestCase):
    def test_accepts_only_the_configured_project_and_canonicalizes(self):
        self.assertEqual(validate_production_supabase_url(PRODUCTION_SUPABASE_URL), PRODUCTION_SUPABASE_URL)
        self.assertEqual(validate_production_supabase_url(PRODUCTION_SUPABASE_URL + "/"), PRODUCTION_SUPABASE_URL)
        self.assertEqual(validate_production_supabase_url("HTTPS://KGSGQVATYLEETYQUFFYA.SUPABASE.CO:443/"), PRODUCTION_SUPABASE_URL)

    def test_rejects_missing_and_non_string_values(self):
        for value in ("", "   ", None, 123):
            with self.subTest(value=value):
                with self.assertRaises(ProductionTargetError):
                    validate_production_supabase_url(value)

    def test_rejects_non_https_and_untrusted_hosts(self):
        for value in (
            "http://kgsgqvatyleetyquffya.supabase.co",
            "https://attacker.example",
            "https://kgsgqvatyleetyquffya.supabase.co.attacker.example",
            "https://kgsgqvatyleetyquffya.supabase.co.evil",
            "https://kgsgqvatyleetyquffya.supabase.co.",
        ):
            with self.subTest(value=value):
                with self.assertRaises(ProductionTargetError):
                    validate_production_supabase_url(value)

    def test_rejects_userinfo_nondefault_ports_and_url_suffixes(self):
        for value in (
            "https://user@kgsgqvatyleetyquffya.supabase.co",
            "https://user:secret@kgsgqvatyleetyquffya.supabase.co",
            "https://kgsgqvatyleetyquffya.supabase.co:8443",
            "https://kgsgqvatyleetyquffya.supabase.co/rest/v1",
            "https://kgsgqvatyleetyquffya.supabase.co?redirect=https://attacker.example",
            "https://kgsgqvatyleetyquffya.supabase.co#fragment",
            "https://kgsgqvatyleetyquffya.supabase.co:not-a-port",
        ):
            with self.subTest(value=value):
                with self.assertRaises(ProductionTargetError):
                    validate_production_supabase_url(value)

    def test_column_verifier_rejects_untrusted_target_before_network(self):
        with patch.dict(os.environ, {
            "SUPABASE_URL": "https://attacker.example",
            "SUPABASE_KEY": "test-only-not-a-secret",
        }, clear=True), patch.object(sys, "argv", ["verify_production_columns.py"]), patch.object(
            verify_production_columns, "request", side_effect=AssertionError("network request must not run")
        ):
            self.assertEqual(verify_production_columns.main(), 2)

    def test_contract_verifier_rejects_untrusted_target_before_network(self):
        with patch.dict(os.environ, {
            "SUPABASE_URL": "https://attacker.example",
            "SUPABASE_KEY": "test-only-not-a-secret",
        }, clear=True), patch.object(sys, "argv", ["verify_production_contract.py"]), patch.object(
            verify_production_contract, "request", side_effect=AssertionError("network request must not run")
        ):
            self.assertEqual(verify_production_contract.main(), 2)

    def test_governance_certifier_rejects_untrusted_target_before_network_or_writes(self):
        with patch.object(production_certification, "self_calibrate", return_value=("https://attacker.example", "test-only-not-a-secret")), patch.object(
            production_certification, "http_probe", side_effect=AssertionError("network request or production write must not run")
        ):
            self.assertEqual(production_certification.main(), 2)


if __name__ == "__main__":
    unittest.main()
