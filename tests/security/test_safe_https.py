import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from scripts.security.safe_https import validate_https_url


class SafeHttpsUrlTests(unittest.TestCase):
    def test_allows_an_explicit_supabase_host(self):
        parsed = validate_https_url(
            "https://kgsgqvatyleetyquffya.supabase.co/rest/v1/",
            ("supabase.co",),
        )
        self.assertEqual(parsed.hostname, "kgsgqvatyleetyquffya.supabase.co")

    def test_allows_an_exact_application_host(self):
        parsed = validate_https_url("https://app.avenize.com/assets/app.js", ("app.avenize.com",))
        self.assertEqual(parsed.hostname, "app.avenize.com")

    def test_rejects_cleartext_and_file_schemes(self):
        for url in ("http://app.avenize.com", "file:///etc/passwd"):
            with self.subTest(url=url), self.assertRaises(ValueError):
                validate_https_url(url, ("app.avenize.com",))

    def test_rejects_unlisted_hosts_credentials_ports_and_literal_ips(self):
        bad_urls = (
            "https://attacker.example/path",
            "https://user:password@app.avenize.com/path",
            "https://app.avenize.com:8443/path",
            "https://127.0.0.1/private",
        )
        for url in bad_urls:
            with self.subTest(url=url), self.assertRaises(ValueError):
                validate_https_url(url, ("app.avenize.com",))


if __name__ == "__main__":
    unittest.main()
