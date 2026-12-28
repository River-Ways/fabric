import unittest
from urllib.request import Request

from scripts.security_http import _validate_https_target


class SafeProbeUrlTests(unittest.TestCase):
    def test_allows_approved_https_origins(self):
        for url in (
            "https://app.avenize.com/",
            "https://avenize.com/",
            "https://api.supabase.com/v1/projects/example",
            "https://kgsgqvatyleetyquffya.supabase.co/rest/v1/",
        ):
            with self.subTest(url=url):
                _validate_https_target(url)

    def test_rejects_untrusted_or_downgraded_targets(self):
        for url in (
            "http://app.avenize.com/",
            "file:///etc/passwd",
            "https://localhost/",
            "https://127.0.0.1/",
            "https://169.254.169.254/latest/meta-data/",
            "https://attacker.example/",
            "https://app.avenize.com.attacker.example/",
            "https://user:password@app.avenize.com/",
            "https://app.avenize.com:8443/",
        ):
            with self.subTest(url=url), self.assertRaises(ValueError):
                _validate_https_target(url)

    def test_validates_request_url(self):
        request = Request("https://kgsgqvatyleetyquffya.supabase.co/rest/v1/")
        _validate_https_target(request.full_url)


if __name__ == "__main__":
    unittest.main()
