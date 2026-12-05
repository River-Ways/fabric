"""Strict HTTPS client for production governance probes.

Only Supabase project hosts and the Supabase Management API are reachable.
The request URL is parsed and validated before opening a socket; file://,
loopback, arbitrary hosts, credentials in URLs, and non-HTTPS schemes are
rejected. TLS certificate verification uses Python's default SSL context.
"""
from __future__ import annotations

import http.client
import re
import ssl
from urllib.parse import urlsplit


_SUPABASE_HOST = re.compile(r"^[a-z0-9-]+\.supabase\.co$")
_ALLOWED_EXACT_HOSTS = {"api.supabase.com", "app.avenize.com"}


def _validate_destination(url: str) -> tuple[str, str]:
    parsed = urlsplit(url)
    host = (parsed.hostname or "").lower()
    if (
        parsed.scheme != "https"
        or parsed.username is not None
        or parsed.password is not None
        or parsed.fragment
        or (parsed.port not in (None, 443))
        or not (host in _ALLOWED_EXACT_HOSTS or _SUPABASE_HOST.fullmatch(host))
    ):
        raise ValueError("Refusing a non-approved HTTPS destination")

    path = parsed.path or "/"
    if not path.startswith("/") or path.startswith("//") or "\\\\" in path or any(part == ".." for part in path.split("/")):
        raise ValueError("Refusing an invalid HTTPS request path")
    if parsed.query:
        path = f"{path}?{parsed.query}"
    return host, path


def request(
    url: str,
    *,
    headers: dict[str, str] | None = None,
    method: str = "GET",
    body: bytes | None = None,
    timeout: int = 20,
) -> tuple[int, object, str]:
    host, path = _validate_destination(url)
    context = ssl.create_default_context()
    # nosemgrep: python.lang.security.audit.httpsconnection-detected.httpsconnection-detected -- Explicit verified SSL context and strict HTTPS host allowlist above.
    connection = http.client.HTTPSConnection(host, context=context, timeout=timeout)
    try:
        connection.request(method, path, body=body, headers=headers or {})
        response = connection.getresponse()
        return response.status, response.headers, response.read().decode("utf-8", errors="replace")
    finally:
        connection.close()
