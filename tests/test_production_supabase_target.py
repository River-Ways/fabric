from __future__ import annotations

import importlib
import os
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = ROOT / "scripts"
sys.path.insert(0, str(SCRIPTS))

from production_supabase_target import (  # noqa: E402
    PRODUCTION_SUPABASE_URL,
    ProductionTargetError,
    validate_production_supabase_url,
)


def load_script_module(name: str, directory: Path):
    sys.path.insert(0, str(directory))
    importlib.invalidate_caches()
    return importlib.import_module(name)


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
        module = load_script_module("verify_production_columns", SCRIPTS)
        with patch.dict(os.environ, {
            "SUPABASE_URL": "https://attacker.example",
            "SUPABASE_KEY": "test-only-not-a-secret",
        }, clear=True), patch.object(sys, "argv", ["verify_production_columns.py"]), patch.object(
            module, "request", side_effect=AssertionError("network request must not run")
        ):
            self.assertEqual(module.main(), 2)

    def test_contract_verifier_rejects_untrusted_target_before_network(self):
        module = load_script_module("verify_production_contract", SCRIPTS)
        with patch.dict(os.environ, {
            "SUPABASE_URL": "https://attacker.example",
            "SUPABASE_KEY": "test-only-not-a-secret",
        }, clear=True), patch.object(sys, "argv", ["verify_production_contract.py"]), patch.object(
            module, "request", side_effect=AssertionError("network request must not run")
        ):
            self.assertEqual(module.main(), 2)

    def test_governance_certifier_rejects_untrusted_target_before_network_or_writes(self):
        module = load_script_module("production_certification", SCRIPTS / "governance")
        with patch.object(module, "self_calibrate", return_value=("https://attacker.example", "test-only-not-a-secret")), patch.object(
            module, "http_probe", side_effect=AssertionError("network request or production write must not run")
        ):
            self.assertEqual(module.main(), 2)


if __name__ == "__main__":
    unittest.main()
