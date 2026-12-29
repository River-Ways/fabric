"""Small HTTPS-only HTTP transport for governance probes.

Redirects are deliberately not followed: credentials are never forwarded to a
different origin. The API mirrors the small response subset used by callers.
"""
from __future__ import annotations
import http.client
import ssl
from urllib.parse import urlsplit


class HeaderMap(dict):
    def get(self, key, default=None):
        wanted = key.lower()
        for name, value in self.items():
            if name.lower() == wanted:
                return value
        return default


class HTTPStatusError(Exception):
    def __init__(self, status: int, reason: str, body: bytes, headers):
        super().__init__(f"HTTP {status}: {reason}")
        self.code = self.status = status
        self.headers = headers
        self._body = body
    def read(self) -> bytes:
        body, self._body = self._body, b""
        return body


class HTTPResponse:
    def __init__(self, status: int, body: bytes, headers):
        self.status, self.headers, self._body = status, headers, body
    def read(self) -> bytes:
        body, self._body = self._body, b""
        return body
    def __enter__(self):
        return self
    def __exit__(self, *_args):
        return False


class Request:
    def __init__(self, url: str, data: bytes | None = None, method: str | None = None, headers=None):
        self.full_url, self.data = url, data
        self.method = method or ("POST" if data is not None else "GET")
        self.headers = dict(headers or {})
    def add_header(self, name: str, value: str) -> None:
        self.headers[name] = value


def urlopen(request: Request | str, timeout: int = 20):
    req = request if isinstance(request, Request) else Request(request)
    parsed = urlsplit(req.full_url)
    if (parsed.scheme.lower() != "https" or not parsed.hostname
            or parsed.username is not None or parsed.password is not None
            or parsed.fragment):
        raise ValueError("Only absolute HTTPS URLs without credentials or fragments are permitted")
    try:
        port = parsed.port or 443
    except ValueError as exc:
        raise ValueError("Invalid HTTPS port") from exc
    if port != 443:
        raise ValueError("Only the standard HTTPS port is permitted")
    path = parsed.path or "/"
    if parsed.query:
        path += "?" + parsed.query
    # Explicit default trust roots, hostname checking, and CERT_REQUIRED; never disable TLS verification.
    connection = http.client.HTTPSConnection(  # nosemgrep: python.lang.security.audit.httpsconnection-detected.httpsconnection-detected
        parsed.hostname, port=port, timeout=timeout, context=ssl.create_default_context()
    )
    try:
        connection.request(req.method, path, body=req.data, headers=req.headers)
        response = connection.getresponse()
        body = response.read()
        headers = HeaderMap(response.getheaders())
        if response.status >= 300:
            raise HTTPStatusError(response.status, response.reason, body, headers)
        return HTTPResponse(response.status, body, headers)
    finally:
        connection.close()
