"""Strict HTTPS-only HTTP helper for production governance probes."""
from __future__ import annotations

import http.client
import re
import ssl
from urllib.parse import urlsplit, urlunsplit


_SUPABASE_HOST = re.compile(r"^[a-z0-9-]+\.supabase\.co$")


def validate_supabase_base(raw: str) -> tuple[str, str]:
    parsed = urlsplit(raw.strip())
    host = (parsed.hostname or "").lower()
    if (
        parsed.scheme != "https"
        or not _SUPABASE_HOST.fullmatch(host)
        or parsed.username
        or parsed.password
        or parsed.port not in (None, 443)
        or parsed.path not in ("", "/")
        or parsed.query
        or parsed.fragment
    ):
        raise ValueError("Supabase base URL must be an HTTPS project origin")
    return f"https://{host}", host


def request_https(
    raw_url: str,
    *,
    allowed_hosts: set[str],
    method: str = "GET",
    headers: dict[str, str] | None = None,
    body: bytes | None = None,
    timeout: int = 20,
) -> tuple[int, dict[str, str], str]:
    """Send one HTTPS request to an exact allowlisted host; do not follow redirects."""
    parsed = urlsplit(raw_url)
    host = (parsed.hostname or "").lower()
    if (
        parsed.scheme != "https"
        or host not in allowed_hosts
        or parsed.username
        or parsed.password
        or parsed.port not in (None, 443)
    ):
        raise ValueError("HTTP target is outside the HTTPS host allowlist")
    path = urlunsplit(("", "", parsed.path or "/", parsed.query, ""))
    # nosemgrep: python.lang.security.audit.httpsconnection-detected.httpsconnection-detected -- explicit ssl.create_default_context() enforces CA and hostname verification; URL scheme/host are allowlisted above.
    connection = http.client.HTTPSConnection(host, timeout=timeout, context=ssl.create_default_context())
    try:
        connection.request(method, path, body=body, headers=headers or {})
        response = connection.getresponse()
        response_headers = {key.lower(): value for key, value in response.getheaders()}
        response_body = response.read().decode("utf-8", errors="replace")
        return response.status, response_headers, response_body
    finally:
        connection.close()
