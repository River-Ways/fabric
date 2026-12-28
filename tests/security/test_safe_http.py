"""Regression tests for the allowlisted HTTPS-only governance transport."""
import unittest

from scripts.governance.safe_http import validate_https_url


class ValidateHttpsUrlTests(unittest.TestCase):
    ALLOWED = ("kgsgqvatyleetyquffya.supabase.co",)

    def test_accepts_exact_production_host_and_preserves_query(self):
        host, target = validate_https_url(
            "https://kgsgqvatyleetyquffya.supabase.co/rest/v1/rpc/health?limit=1",
            self.ALLOWED,
        )
        self.assertEqual(host, "kgsgqvatyleetyquffya.supabase.co")
        self.assertEqual(target, "/rest/v1/rpc/health?limit=1")

    def test_rejects_file_scheme(self):
        with self.assertRaises(ValueError):
            validate_https_url("file:///etc/passwd", self.ALLOWED)

    def test_rejects_plain_http(self):
        with self.assertRaises(ValueError):
            validate_https_url("http://kgsgqvatyleetyquffya.supabase.co/rest/v1", self.ALLOWED)

    def test_rejects_unlisted_supabase_project(self):
        with self.assertRaises(ValueError):
            validate_https_url("https://attacker.supabase.co/rest/v1", self.ALLOWED)

    def test_rejects_embedded_credentials(self):
        with self.assertRaises(ValueError):
            validate_https_url(
                "https://user:password@kgsgqvatyleetyquffya.supabase.co/rest/v1",
                self.ALLOWED,
            )

    def test_rejects_nonstandard_port(self):
        with self.assertRaises(ValueError):
            validate_https_url("https://kgsgqvatyleetyquffya.supabase.co:8443/rest/v1", self.ALLOWED)

    def test_rejects_fragment(self):
        with self.assertRaises(ValueError):
            validate_https_url("https://kgsgqvatyleetyquffya.supabase.co/rest/v1#fragment", self.ALLOWED)


if __name__ == "__main__":
    unittest.main()
