#!/usr/bin/env python3
"""Unit tests for the HTTP-only transport used by governance probes."""
from __future__ import annotations

import unittest
import urllib.error
import urllib.request
from email.message import Message
from unittest.mock import patch

from safe_http import safe_urlopen


class FakeResponse:
    def __init__(self, status: int = 200):
        self.status = status
        self.reason = "OK" if status < 400 else "Forbidden"
        self.headers = Message()

    def read(self) -> bytes:
        return b"response-body"


class FakeConnection:
    instances: list["FakeConnection"] = []

    def __init__(self, host: str, port: int, **kwargs: object):
        self.host = host
        self.port = port
        self.kwargs = kwargs
        self.request_args = None
        self.closed = False
        self.response = FakeResponse()
        self.instances.append(self)

    def request(self, method: str, target: str, body: bytes | None = None, headers=None):
        self.request_args = (method, target, body, headers or {})

    def getresponse(self) -> FakeResponse:
        return self.response

    def close(self) -> None:
        self.closed = True


class SafeHTTPTests(unittest.TestCase):
    def setUp(self) -> None:
        FakeConnection.instances.clear()

    @patch("http.client.HTTPSConnection", FakeConnection)
    def test_https_request_preserves_method_path_headers_and_body(self) -> None:
        request = urllib.request.Request(
            "https://api.example.test/v1/check?limit=2",
            data=b'{"ok":true}',
            headers={"X-Probe": "customer-one"},
            method="POST",
        )
        response = safe_urlopen(request, timeout=7)

        self.assertEqual(response.status, 200)
        self.assertEqual(response.read(), b"response-body")
        connection = FakeConnection.instances[0]
        self.assertEqual(connection.host, "api.example.test")
        self.assertEqual(connection.port, 443)
        self.assertEqual(
            connection.request_args,
            ("POST", "/v1/check?limit=2", b'{"ok":true}', {"X-probe": "customer-one"}),
        )
        self.assertTrue(connection.closed)

    @patch("http.client.HTTPConnection", FakeConnection)
    def test_plain_http_is_limited_to_loopback(self) -> None:
        response = safe_urlopen("http://127.0.0.1:54321/health")
        self.assertEqual(response.status, 200)
        self.assertEqual(FakeConnection.instances[0].host, "127.0.0.1")
        self.assertEqual(FakeConnection.instances[0].port, 54321)

    def test_rejects_file_and_other_non_http_schemes(self) -> None:
        for url in ("file:///etc/passwd", "ftp://example.test/file", "javascript:alert(1)"):
            with self.subTest(url=url), self.assertRaises(ValueError):
                safe_urlopen(url)

    def test_rejects_non_loopback_plain_http(self) -> None:
        with self.assertRaises(ValueError):
            safe_urlopen("http://api.example.test/private")

    def test_rejects_embedded_url_credentials(self) -> None:
        with self.assertRaises(ValueError):
            safe_urlopen("https://user:password@api.example.test/")

    @patch("http.client.HTTPSConnection", FakeConnection)
    def test_http_errors_keep_status_and_response_body(self) -> None:
        FakeConnection.response_status = 403
        original_getresponse = FakeConnection.getresponse

        def forbidden(self):
            return FakeResponse(403)

        FakeConnection.getresponse = forbidden
        try:
            with self.assertRaises(urllib.error.HTTPError) as raised:
                safe_urlopen("https://api.example.test/denied")
            self.assertEqual(raised.exception.code, 403)
            self.assertEqual(raised.exception.read(), b"response-body")
        finally:
            FakeConnection.getresponse = original_getresponse


if __name__ == "__main__":
    unittest.main()
