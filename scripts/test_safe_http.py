#!/usr/bin/env python3
"""Regression tests for the strict outbound URL allowlist."""
import unittest
from urllib.request import Request

from safe_http import _NoRedirectHandler, validate_https_target


class SafeHttpTargetTests(unittest.TestCase):
    def test_allows_supabase_project_subdomain(self):
        self.assertEqual(
            validate_https_target(
                "https://kgsgqvatyleetyquffya.supabase.co/rest/v1/",
                allowed_suffixes=("supabase.co",),
            ),
            "https://kgsgqvatyleetyquffya.supabase.co/rest/v1/",
        )

    def test_allows_exact_avenize_host(self):
        self.assertEqual(
            validate_https_target(
                Request("https://app.avenize.com/assets/app.js"),
                allowed_hosts=("app.avenize.com",),
            ),
            "https://app.avenize.com/assets/app.js",
        )

    def test_rejects_non_https_and_file_schemes(self):
        for url in ("http://app.avenize.com/", "file:///etc/passwd"):
            with self.subTest(url=url), self.assertRaises(ValueError):
                validate_https_target(url, allowed_hosts=("app.avenize.com",))

    def test_rejects_untrusted_hosts_and_suffix_confusion(self):
        for url in (
            "https://evil.example/",
            "https://app.avenize.com.evil.example/",
            "https://supabase.co.evil.example/",
        ):
            with self.subTest(url=url), self.assertRaises(ValueError):
                validate_https_target(
                    url,
                    allowed_hosts=("app.avenize.com",),
                    allowed_suffixes=("supabase.co",),
                )

    def test_rejects_userinfo_nonstandard_ports_and_fragments(self):
        for url in (
            "https://app.avenize.com@evil.example/",
            "https://app.avenize.com:8443/",
            "https://app.avenize.com/#fragment",
        ):
            with self.subTest(url=url), self.assertRaises(ValueError):
                validate_https_target(url, allowed_hosts=("app.avenize.com",))

    def test_redirects_are_blocked(self):
        handler = _NoRedirectHandler()
        request = Request("https://app.avenize.com/")
        with self.assertRaises(ValueError):
            handler.redirect_request(request, None, 302, "Found", {}, "https://evil.example/")


if __name__ == "__main__":
    unittest.main()
