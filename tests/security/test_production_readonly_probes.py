"""Read-only production verification must never invoke mutation-capable RPCs."""
from __future__ import annotations

import importlib.util
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]


def load_script(name: str):
    path = ROOT / "scripts" / f"{name}.py"
    spec = importlib.util.spec_from_file_location(name, path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"cannot load {path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


CONTRACT = load_script("verify_production_contract")
COLUMNS = load_script("verify_production_columns")


class ProductionReadOnlyProbeTests(unittest.TestCase):
    def test_read_only_rpc_presence_uses_openapi_get_and_never_posts(self):
        with patch.object(CONTRACT, "openapi_has_rpc", return_value=True) as openapi:
            with patch.object(CONTRACT, "request") as request:
                self.assertEqual(
                    CONTRACT.rpc_status(
                        "https://example.supabase.co",
                        "settle_provider_payment",
                        "public-key",
                        ["p_provider text"],
                        read_only=True,
                    ),
                    (True, None),
                )
                openapi.assert_called_once()
                request.assert_not_called()

    def test_read_only_rpc_presence_remains_unknown_when_openapi_is_unavailable(self):
        with patch.object(CONTRACT, "openapi_has_rpc", return_value=None):
            with patch.object(CONTRACT, "request") as request:
                self.assertEqual(
                    CONTRACT.rpc_status(
                        "https://example.supabase.co",
                        "protected_rpc",
                        "public-key",
                        ["p_id uuid"],
                        read_only=True,
                    ),
                    (None, None),
                )
                request.assert_not_called()

    def test_anonymous_openapi_absence_is_not_misreported_as_missing_rpc(self):
        with patch.object(CONTRACT, "openapi_has_rpc", return_value=False):
            self.assertEqual(
                CONTRACT.rpc_status(
                    "https://example.supabase.co",
                    "service_role_only_rpc",
                    "public-key",
                    ["p_id uuid"],
                    read_only=True,
                ),
                (None, None),
            )

    def test_service_role_openapi_can_confirm_rpc_absence_without_posting(self):
        with patch.object(CONTRACT, "openapi_has_rpc", return_value=False):
            with patch.object(CONTRACT, "request") as request:
                self.assertEqual(
                    CONTRACT.rpc_status(
                        "https://example.supabase.co",
                        "missing_rpc",
                        "service-role-key",
                        ["p_id uuid"],
                        read_only=True,
                        read_only_authoritative=True,
                    ),
                    (False, None),
                )
                request.assert_not_called()

    def test_column_probe_limit_truncation_is_blocked(self):
        with tempfile.TemporaryDirectory() as directory:
            report = str(Path(directory) / "columns.json")
            with patch.dict(os.environ, {"SUPABASE_URL": "https://example.supabase.co", "SUPABASE_KEY": "public-key"}):
                with patch.object(COLUMNS, "extract_frontend_columns", return_value={"contacts": {"id", "name"}}):
                    with patch.object(COLUMNS, "probe_column", return_value="ok"):
                        with patch.object(sys, "argv", ["verify_production_columns.py", "--require-confirmed", "--limit", "1", "--json", report]):
                            self.assertEqual(COLUMNS.main(), 2)
    def test_column_probe_unknown_is_blocked_when_confirmation_is_required(self):
        with tempfile.TemporaryDirectory() as directory:
            report = str(Path(directory) / "columns.json")
            with patch.dict(os.environ, {"SUPABASE_URL": "https://example.supabase.co", "SUPABASE_KEY": "public-key"}):
                with patch.object(COLUMNS, "extract_frontend_columns", return_value={"contacts": {"id"}}):
                    with patch.object(COLUMNS, "probe_column", return_value="unknown"):
                        with patch.object(sys, "argv", ["verify_production_columns.py", "--require-confirmed", "--json", report]):
                            self.assertEqual(COLUMNS.main(), 2)


if __name__ == "__main__":
    unittest.main()
