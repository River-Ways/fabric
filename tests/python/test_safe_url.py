"""Contract tests for scripts/lib/safe_url.py.

Run with:  python3 -m unittest discover -s tests/python -v
"""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts" / "lib"))

from safe_url import require_http_url  # noqa: E402


class AllowedUrls(unittest.TestCase):
    def test_https_with_host_passes_through_unchanged(self):
        url = "https://project.supabase.co/rest/v1/"
        self.assertEqual(require_http_url(url), url)

    def test_http_allowed_for_local_operator_runs(self):
        self.assertEqual(require_http_url("http://127.0.0.1:4173/"), "http://127.0.0.1:4173/")

    def test_uppercase_scheme_is_accepted(self):
        self.assertEqual(require_http_url("HTTPS://example.test/x"), "HTTPS://example.test/x")

    def test_query_and_path_preserved(self):
        url = "https://example.test/a/b?x=1&y=2"
        self.assertEqual(require_http_url(url), url)


class RejectedSchemes(unittest.TestCase):
    def test_file_scheme_rejected(self):
        with self.assertRaises(ValueError):
            require_http_url("file:///etc/passwd")

    def test_ftp_scheme_rejected(self):
        with self.assertRaises(ValueError):
            require_http_url("ftp://example.test/x")

    def test_data_uri_rejected(self):
        with self.assertRaises(ValueError):
            require_http_url("data:text/plain;base64,QQ==")

    def test_javascript_scheme_rejected(self):
        with self.assertRaises(ValueError):
            require_http_url("javascript:alert(1)")


class RejectedShapes(unittest.TestCase):
    def test_scheme_relative_url_rejected(self):
        with self.assertRaises(ValueError):
            require_http_url("//example.test/x")

    def test_empty_value_rejected(self):
        with self.assertRaises(ValueError):
            require_http_url("")

    def test_plain_text_rejected(self):
        with self.assertRaises(ValueError):
            require_http_url("not a url")

    def test_http_without_host_rejected(self):
        with self.assertRaises(ValueError):
            require_http_url("http:///path")

    def test_error_message_names_the_scheme_only(self):
        try:
            require_http_url("file:///etc/passwd")
        except ValueError as exc:
            self.assertIn("file", str(exc))
            self.assertNotIn("/etc/passwd", str(exc))


if __name__ == "__main__":
    unittest.main()
