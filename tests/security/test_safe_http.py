#!/usr/bin/env python3
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts"))
from security.safe_http import (
    validate_avenize_asset_url,
    validate_supabase_base,
    validate_supabase_management_url,
    validate_supabase_request_url,
)


class SafeHttpTests(unittest.TestCase):
    def test_supabase_base_requires_https_project_host(self):
        self.assertEqual(validate_supabase_base("https://project-ref.supabase.co/"), "https://project-ref.supabase.co")
        for value in (
            "http://project-ref.supabase.co",
            "file:///etc/passwd",
            "https://evil.example",
            "https://project-ref.supabase.co@evil.example",
            "https://project-ref.supabase.co:8443",
            "https://project-ref.supabase.co/path",
        ):
            self.assertIsNone(validate_supabase_base(value), value)

    def test_supabase_request_url_requires_allowed_path(self):
        safe = "https://project-ref.supabase.co/rest/v1/businesses?select=id"
        self.assertEqual(validate_supabase_request_url(safe, ("/rest/v1/",)), safe)
        self.assertIsNone(validate_supabase_request_url("https://project-ref.supabase.co/storage/v1/bucket", ("/rest/v1/",)))
        self.assertIsNone(validate_supabase_request_url("https://project-ref.supabase.co/rest/v1/../auth", ("/rest/v1/",)))
        self.assertIsNone(validate_supabase_request_url("file:///etc/passwd", ("/rest/v1/",)))

    def test_management_api_requires_exact_supabase_host(self):
        safe = "https://api.supabase.com/v1/projects/project-ref/advisors/security/findings"
        self.assertEqual(validate_supabase_management_url(safe), safe)
        self.assertIsNone(validate_supabase_management_url("https://evil.example/v1/projects/project-ref"))
        self.assertIsNone(validate_supabase_management_url("http://api.supabase.com/v1/projects/project-ref"))

    def test_avenize_asset_host_is_exact(self):
        self.assertEqual(validate_avenize_asset_url("https://app.avenize.com/assets/app.js"), "https://app.avenize.com/assets/app.js")
        self.assertIsNone(validate_avenize_asset_url("https://evil.example/assets/app.js"))
        self.assertIsNone(validate_avenize_asset_url("http://app.avenize.com/assets/app.js"))


if __name__ == "__main__":
    unittest.main()
