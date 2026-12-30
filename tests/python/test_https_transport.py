from __future__ import annotations

import pathlib
import ssl
import sys
import unittest
from unittest.mock import ANY, Mock, patch

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2] / "scripts"))

from https_transport import HTTPStatusError, Request, urlopen


class HttpsTransportTests(unittest.TestCase):
    @patch("https_transport.http.client.HTTPSConnection")
    def test_sends_method_path_query_body_and_headers(self, connection_factory):
        connection = connection_factory.return_value
        response = Mock(status=200, getheaders=lambda: [("Content-Type", "application/json")])
        response.read.return_value = b'{"ok":true}'
        connection.getresponse.return_value = response

        request = Request(
            "https://api.example.test/v1/check?mode=full",
            data=b'{"x":1}',
            method="POST",
            headers={"Authorization": "Bearer test"},
        )
        with urlopen(request, timeout=7) as result:
            self.assertEqual(result.status, 200)
            self.assertEqual(result.read(), b'{"ok":true}')
            self.assertEqual(result.headers.get("content-type"), "application/json")

        connection_factory.assert_called_once_with(
            "api.example.test", port=443, timeout=7, context=ANY
        )
        tls_context = connection_factory.call_args.kwargs["context"]
        self.assertTrue(tls_context.check_hostname)
        self.assertEqual(tls_context.verify_mode, ssl.CERT_REQUIRED)
        connection.request.assert_called_once_with(
            "POST", "/v1/check?mode=full", body=b'{"x":1}',
            headers={"Authorization": "Bearer test"},
        )
        connection.close.assert_called_once()

    def test_rejects_non_https_credentials_fragments_and_nonstandard_ports(self):
        invalid = (
            "http://api.example.test/",
            "https://user:pass@api.example.test/",
            "https://api.example.test/path#fragment",
            "https://api.example.test:8443/",
            "https://api.example.test:bad/",
        )
        for url in invalid:
            with self.subTest(url=url), self.assertRaises(ValueError):
                urlopen(url)

    @patch("https_transport.http.client.HTTPSConnection")
    def test_rejects_redirect_without_following_it(self, connection_factory):
        connection = connection_factory.return_value
        response = Mock(status=302, reason="Found", getheaders=lambda: [("Location", "https://elsewhere.test/")])
        response.read.return_value = b"redirect"
        connection.getresponse.return_value = response

        with self.assertRaises(HTTPStatusError) as raised:
            urlopen("https://api.example.test/")
        self.assertEqual(raised.exception.code, 302)
        self.assertEqual(raised.exception.read(), b"redirect")
        connection.close.assert_called_once()


if __name__ == "__main__":
    unittest.main()
