import unittest

from scripts.safe_http import validate_http_url


class SafeHttpUrlTests(unittest.TestCase):
    def test_accepts_public_https_and_local_test_http(self):
        self.assertEqual(
            validate_http_url("https://api.supabase.com/v1/projects"),
            "https://api.supabase.com/v1/projects",
        )
        self.assertEqual(
            validate_http_url("http://127.0.0.1:54321/rest/v1"),
            "http://127.0.0.1:54321/rest/v1",
        )

    def test_rejects_non_http_schemes_and_external_plain_http(self):
        for url in (
            "file:///etc/passwd",
            "ftp://example.com/data",
            "http://example.com/api",
            "https://user:password@example.com/api",
            "https://127.0.0.1/api",
            "https://example.com:8443/api",
            "https://metadata.google.internal/computeMetadata/v1",
        ):
            with self.subTest(url=url):
                with self.assertRaises(ValueError):
                    validate_http_url(url)


if __name__ == "__main__":
    unittest.main()
