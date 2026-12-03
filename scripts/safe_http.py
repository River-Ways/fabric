#!/usr/bin/env python3
"""Small, fail-closed HTTP client for repository verification scripts.

urllib.request.urlopen accepts file:// URLs. Verification URLs may be supplied
through environment variables or CLI arguments, so use an HTTP(S)-only transport
and permit plain HTTP solely for an explicit loopback development endpoint.
"""
from __future__ import annotations

import http.client
import io
import ssl
import urllib.error
import urllib.parse
from dataclasses import dataclass
from email.message import Message
from typing import Mapping


@dataclass
class SafeHTTPResponse:
    status: int
    headers: Message
    body: bytes

    def read(self) -> bytes:
        return self.body

    def __enter__(self) -> "SafeHTTPResponse":
        return self

    def __exit__(self, *_exc: object) -> None:
        return None


def _request_parts(request: object) -> tuple[str, str, Mapping[str, str], bytes | None]:
    if isinstance(request, str):
        return request, "GET", {}, None

    url = getattr(request, "full_url", None)
    method_getter = getattr(request, "get_method", None)
    if not isinstance(url, str) or not callable(method_getter):
        raise TypeError("safe_urlopen expects a URL string or urllib Request")
    headers_getter = getattr(request, "header_items", None)
    headers = dict(headers_getter()) if callable(headers_getter) else {}
    body = getattr(request, "data", None)
    return url, str(method_getter()).upper(), headers, body


def safe_urlopen(request: object, timeout: float = 20) -> SafeHTTPResponse:
    """Fetch an HTTP(S) URL without urllib's file:// or other non-network handlers."""
    url, method, headers, body = _request_parts(request)
    parsed = urllib.parse.urlsplit(url)

    if parsed.scheme not in {"https", "http"}:
        raise ValueError("Only HTTPS URLs are permitted")
    if not parsed.hostname or parsed.username is not None or parsed.password is not None:
        raise ValueError("URL must have a hostname and no embedded credentials")

    host = parsed.hostname.lower()
    if parsed.scheme == "http" and host not in {"localhost", "127.0.0.1", "::1"}:
        raise ValueError("Plain HTTP is permitted only for loopback development endpoints")

    try:
        port = parsed.port or (443 if parsed.scheme == "https" else 80)
    except ValueError as exc:
        raise ValueError("URL contains an invalid port") from exc

    target = urllib.parse.urlunsplit(("", "", parsed.path or "/", parsed.query, ""))
    if parsed.scheme == "https":
        connection: http.client.HTTPConnection = http.client.HTTPSConnection(  # nosemgrep: python.lang.security.audit.httpsconnection-detected.httpsconnection-detected -- explicit default SSL context verifies CA certificates
            host, port, timeout=timeout, context=ssl.create_default_context()
        )
    else:
        connection = http.client.HTTPConnection(host, port, timeout=timeout)

    try:
        connection.request(method, target, body=body, headers=dict(headers))
        response = connection.getresponse()
        payload = response.read()
        result = SafeHTTPResponse(response.status, response.headers, payload)
        if response.status >= 400:
            raise urllib.error.HTTPError(
                url, response.status, response.reason, response.headers, io.BytesIO(payload)
            )
        return result
    finally:
        connection.close()
