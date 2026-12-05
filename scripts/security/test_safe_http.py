#!/usr/bin/env python3
"""Regression tests for the strict governance HTTPS destination policy."""
import unittest

from safe_http import _validate_destination


class SafeHttpDestinationTests(unittest.TestCase):
    def test_accepts_supabase_project_https_urls(self):
        self.assertEqual(
            _validate_destination("https://kgsgqvatyleetyquffya.supabase.co/rest/v1/"),
            ("kgsgqvatyleetyquffya.supabase.co", "/rest/v1/"),
        )

    def test_accepts_supabase_management_api(self):
        self.assertEqual(
            _validate_destination("https://api.supabase.com/v1/projects/example/advisors"),
            ("api.supabase.com", "/v1/projects/example/advisors"),
        )

    def test_accepts_canonical_application_origin(self):
        self.assertEqual(
            _validate_destination("https://app.avenize.com/"),
            ("app.avenize.com", "/"),
        )

    def test_rejects_non_https_and_file_schemes(self):
        for url in ("http://kgsgqvatyleetyquffya.supabase.co/rest/v1", "file:///etc/passwd"):
            with self.subTest(url=url), self.assertRaises(ValueError):
                _validate_destination(url)

    def test_rejects_unapproved_hosts_and_loopback(self):
        for url in ("https://evil.example.com/path", "https://127.0.0.1/admin"):
            with self.subTest(url=url), self.assertRaises(ValueError):
                _validate_destination(url)

    def test_rejects_embedded_credentials_and_nonstandard_ports(self):
        for url in (
            "https://user:password@kgsgqvatyleetyquffya.supabase.co/rest/v1",
            "https://kgsgqvatyleetyquffya.supabase.co:8443/rest/v1",
        ):
            with self.subTest(url=url), self.assertRaises(ValueError):
                _validate_destination(url)

    def test_rejects_path_traversal_and_fragments(self):
        for url in (
            "https://kgsgqvatyleetyquffya.supabase.co/../admin",
            "https://kgsgqvatyleetyquffya.supabase.co/rest/v1#fragment",
        ):
            with self.subTest(url=url), self.assertRaises(ValueError):
                _validate_destination(url)


if __name__ == "__main__":
    unittest.main(verbosity=2)
