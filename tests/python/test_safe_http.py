import sys
import unittest
from pathlib import Path
from urllib.request import Request

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))
from security.safe_http import validate_http_url


class SafeHttpTests(unittest.TestCase):
    def test_accepts_supabase_https_project(self):
        url = "https://kgsgqvatyleetyquffya.supabase.co/rest/v1/rpc/check"
        self.assertEqual(validate_http_url(url, allowed_suffixes=(".supabase.co",)), url)

    def test_accepts_explicit_management_api_host(self):
        url = "https://api.supabase.com/v1/projects/ref/advisors/security/findings"
        self.assertEqual(validate_http_url(url, allowed_hosts={"api.supabase.com"}), url)

    def test_accepts_local_http_only_when_explicitly_enabled(self):
        url = "http://127.0.0.1:80/rest/v1"
        self.assertEqual(validate_http_url(url, allow_local=True), url)

    def test_accepts_only_the_local_supabase_api_port(self):
        url = "http://127.0.0.1:54321/rest/v1"
        self.assertEqual(validate_http_url(url, allow_local=True), url)
        with self.assertRaises(ValueError):
            validate_http_url("http://127.0.0.1:54322/rest/v1", allow_local=True)

    def test_rejects_file_scheme(self):
        with self.assertRaises(ValueError):
            validate_http_url("file:///etc/passwd", allowed_suffixes=(".supabase.co",))

    def test_rejects_untrusted_host(self):
        with self.assertRaises(ValueError):
            validate_http_url("https://evil.example/path", allowed_suffixes=(".supabase.co",))

    def test_rejects_supabase_lookalike_suffix(self):
        with self.assertRaises(ValueError):
            validate_http_url(
                "https://kgsgqvatyleetyquffya.supabase.co.evil.example/",
                allowed_suffixes=(".supabase.co",),
            )

    def test_rejects_embedded_credentials(self):
        with self.assertRaises(ValueError):
            validate_http_url(
                "https://user:pass@kgsgqvatyleetyquffya.supabase.co/",
                allowed_suffixes=(".supabase.co",),
            )

    def test_rejects_nonstandard_port(self):
        with self.assertRaises(ValueError):
            validate_http_url(
                "https://kgsgqvatyleetyquffya.supabase.co:8443/",
                allowed_suffixes=(".supabase.co",),
            )

    def test_request_object_is_accepted_by_validation(self):
        req = Request("https://kgsgqvatyleetyquffya.supabase.co/rest/v1")
        self.assertEqual(
            validate_http_url(req.full_url, allowed_suffixes=(".supabase.co",)),
            req.full_url,
        )


if __name__ == "__main__":
    unittest.main()
