import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))

from safe_http import same_origin_url, validate_https_url


class SafeHttpTests(unittest.TestCase):
    def test_allows_known_avenize_and_supabase_hosts(self):
        self.assertEqual(validate_https_url("https://app.avenize.com").hostname, "app.avenize.com")
        self.assertEqual(validate_https_url("https://kgsgqvatyleetyquffya.supabase.co").hostname, "kgsgqvatyleetyquffya.supabase.co")
        self.assertEqual(validate_https_url("https://api.supabase.com").hostname, "api.supabase.com")

    def test_rejects_non_https_local_and_ip_literal_destinations(self):
        for value in (
            "http://app.avenize.com",
            "file:///etc/passwd",
            "https://127.0.0.1",
            "https://localhost",
            "https://app.avenize.com:8443",
            "https://user:pass@app.avenize.com",
            "https://attacker.example",
        ):
            with self.subTest(value=value):
                with self.assertRaises(ValueError):
                    validate_https_url(value)

    def test_asset_url_must_remain_same_origin(self):
        self.assertEqual(
            same_origin_url("https://app.avenize.com", "/assets/app.js"),
            "https://app.avenize.com/assets/app.js",
        )
        with self.assertRaises(ValueError):
            same_origin_url("https://app.avenize.com", "//attacker.example/payload.js")
        with self.assertRaises(ValueError):
            same_origin_url("https://app.avenize.com", "file:///etc/passwd")


if __name__ == "__main__":
    unittest.main()
