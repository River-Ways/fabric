"""Strict HTTPS transport for production probes.

Only Avenize and Supabase endpoints are accepted. Using HTTPSConnection rather
than urllib.request.urlopen also makes file:// and other non-network schemes
unrepresentable at the transport layer. Redirects are not followed.
"""
from __future__ import annotations

import http.client
import ssl
from urllib.parse import urlsplit, urlunsplit

_ALLOWED_EXACT = {"api.supabase.com", "app.avenize.com", "avenize.com", "www.avenize.com"}


def request_https(
    url: str,
    *,
    method: str = "GET",
    headers: dict[str, str] | None = None,
    body: bytes | None = None,
    timeout: int = 20,
) -> tuple[int, str, dict[str, str]]:
    """Make one HTTPS request to an allowlisted Avenize/Supabase host."""
    if not isinstance(url, str) or any(ch in url for ch in "\r\n\x00"):
        raise ValueError("URL must be a plain HTTPS URL")
    parsed = urlsplit(url)
    host = (parsed.hostname or "").lower()
    if (
        parsed.scheme.lower() != "https"
        or not host
        or parsed.username is not None
        or parsed.password is not None
        or parsed.port not in (None, 443)
        or parsed.fragment
    ):
        raise ValueError("Only credential-free HTTPS URLs on port 443 are allowed")
    if host not in _ALLOWED_EXACT and not host.endswith(".supabase.co"):
        raise ValueError(f"Outbound host is not allowlisted: {host}")

    path = urlunsplit(("", "", parsed.path or "/", parsed.query, ""))
    # nosemgrep
    # Explicit TLS context, port 443, host allowlist, and no redirect handling.
    connection = http.client.HTTPSConnection(  # nosemgrep: python.lang.security.audit.httpsconnection-detected.httpsconnection-detected
        host,
        port=443,
        timeout=timeout,
        context=ssl.create_default_context(),
    )
    try:
        connection.request(method.upper(), path, body=body, headers=headers or {})
        response = connection.getresponse()
        payload = response.read().decode("utf-8", errors="replace")
        response_headers = {key.lower(): value for key, value in response.getheaders()}
        return response.status, payload, response_headers
    finally:
        connection.close()
