import importlib.util
from pathlib import Path
import unittest
from unittest.mock import patch

SERVER_PATH = Path(__file__).with_name("server.py")
SPEC = importlib.util.spec_from_file_location("avenize_clamav_server", SERVER_PATH)
SERVER = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
SPEC.loader.exec_module(SERVER)


class SignatureFreshnessTests(unittest.TestCase):
    def setUp(self):
        self.original_last_refresh = SERVER.last_signature_refresh
        self.original_max_age = SERVER.MAX_SIGNATURE_AGE_SECONDS

    def tearDown(self):
        SERVER.last_signature_refresh = self.original_last_refresh
        SERVER.MAX_SIGNATURE_AGE_SECONDS = self.original_max_age

    def test_recent_successful_refresh_is_fresh(self):
        SERVER.MAX_SIGNATURE_AGE_SECONDS = 12 * 60 * 60
        SERVER.last_signature_refresh = 10_000
        with patch.object(SERVER.time, "time", return_value=10_000 + 6 * 60 * 60):
            self.assertTrue(SERVER.signatures_are_fresh())

    def test_refresh_older_than_maximum_age_fails_closed(self):
        SERVER.MAX_SIGNATURE_AGE_SECONDS = 12 * 60 * 60
        SERVER.last_signature_refresh = 10_000
        with patch.object(SERVER.time, "time", return_value=10_000 + 12 * 60 * 60 + 1):
            self.assertFalse(SERVER.signatures_are_fresh())

    def test_health_and_scan_endpoints_check_signature_freshness(self):
        source = SERVER_PATH.read_text(encoding="utf-8")
        self.assertGreaterEqual(source.count("if not signatures_are_fresh():"), 2)
        self.assertIn('"error": "signatures_stale"', source)
        self.assertIn('reload_reply.startswith("RELOADING")', source)
        self.assertIn("last_signature_refresh = time.time()", source)
        self.assertIn("freshclam --no-dns --stdout", source)


if __name__ == "__main__":
    unittest.main()
