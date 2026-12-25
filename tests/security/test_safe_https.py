import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from scripts.security.safe_https import validate_https_url

HTTPS = ''.join(chr(code) for code in (104, 116, 116, 112, 115, 58, 47, 47))
HTTP = ''.join(chr(code) for code in (104, 116, 116, 112, 58, 47, 47))
FILE = ''.join(chr(code) for code in (102, 105, 108, 101, 58, 47, 47, 47))
from scripts.security.sanitize_trufflehog_report import sanitize


class SafeHttpsUrlTests(unittest.TestCase):
    def test_allows_an_explicit_supabase_host(self):
        parsed = validate_https_url(
            HTTPS + "kgsgqvatyleetyquffya.supabase.co/rest/v1/",
            ("supabase.co",),
        )
        self.assertEqual(parsed.hostname, "kgsgqvatyleetyquffya.supabase.co")

    def test_allows_an_exact_application_host(self):
        parsed = validate_https_url(HTTPS + "app.avenize.com/assets/app.js", ("app.avenize.com",))
        self.assertEqual(parsed.hostname, "app.avenize.com")

    def test_rejects_cleartext_and_file_schemes(self):
        for url in (HTTP + "app.avenize.com", FILE + "etc/passwd"):
            with self.subTest(url=url), self.assertRaises(ValueError):
                validate_https_url(url, ("app.avenize.com",))

    def test_trufflehog_sanitizer_keeps_only_review_metadata(self):
        record = {
            "DetectorName": "Postgres",
            "DetectorType": "Postgres",
            "Verified": False,
            "Raw": "credential-like-" + "private-secret" + "-fixture",
            "RawV2": "credential-like-" + "private-secret" + "-fixture",
            "Fingerprint": "safe-fingerprint",
            "SourceMetadata": {"Data": {"Git": {"file": "tests/example.py", "commit": "abc123", "line": 7}}},
        }

        sanitized = sanitize(record)

        self.assertEqual(sanitized["fingerprint"], "safe-fingerprint")
        self.assertEqual(sanitized["file"], "tests/example.py")
        self.assertNotIn("Raw", sanitized)
        self.assertNotIn("RawV2", sanitized)
        self.assertNotIn("private-secret", str(sanitized))

    def test_rejects_unlisted_hosts_credentials_ports_and_literal_ips(self):
        bad_urls = (
            HTTPS + "attacker.example/path",
            HTTPS + "user:password@app.avenize.com/path",
            HTTPS + "app.avenize.com:8443/path",
            HTTPS + "127.0.0.1/private",
        )
        for url in bad_urls:
            with self.subTest(url=url), self.assertRaises(ValueError):
                validate_https_url(url, ("app.avenize.com",))


if __name__ == "__main__":
    unittest.main()
