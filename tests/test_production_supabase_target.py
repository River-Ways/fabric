from __future__ import annotations

import importlib
import os
import subprocess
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

    def test_production_target_cli_rejects_untrusted_host(self):
        result = subprocess.run(
            [sys.executable, str(SCRIPTS / "production_supabase_target.py"), "https://attacker.example"],
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(result.returncode, 2)
        self.assertEqual(result.stdout, "")
        self.assertIn("pinned to", result.stderr)

    def test_rpc_probe_rejects_untrusted_target_before_network(self):
        module = load_script_module("probe_rpc_presence", SCRIPTS)
        with patch.object(sys, "argv", [
            "probe_rpc_presence.py", "governance_overview",
            "https://attacker.example", "test-only-not-a-secret",
        ]), patch.object(
            module, "probe", side_effect=AssertionError("network request must not run")
        ):
            self.assertEqual(module.main(), 2)

    def test_verify_production_shell_validates_before_sending_key(self):
        source = (ROOT / "scripts" / "verify-production.sh").read_text(encoding="utf-8")
        validate_at = source.index('python3 scripts/production_supabase_target.py "$BASE"')
        export_at = source.index('export SUPABASE_URL="$BASE"')
        probe_at = source.index('curl -s -w')
        self.assertLess(validate_at, export_at)
        self.assertLess(validate_at, probe_at)

    def test_payment_proof_validates_both_supabase_url_sources(self):
        source = (ROOT / "scripts" / "payment-production-proof.mjs").read_text(encoding="utf-8")
        self.assertIn("validateProductionSupabaseUrl(SUPABASE_URL)", source)
        self.assertIn("validateProductionSupabaseUrl(url)", source)

    def test_governance_certifier_rejects_untrusted_target_before_network_or_writes(self):
        module = load_script_module("production_certification", SCRIPTS / "governance")
        with patch.object(module, "self_calibrate", return_value=("https://attacker.example", "test-only-not-a-secret")), patch.object(
            module, "http_probe", side_effect=AssertionError("network request or production write must not run")
        ):
            self.assertEqual(module.main(), 2)


if __name__ == "__main__":
    unittest.main()
