"""HTTPS-only outbound helper for governance probes.

Unlike urllib.request.urlopen, this transport cannot interpret a file:// URL.
Every caller must provide the host allowlist appropriate to its data source.
Redirects are not followed automatically; a redirected target needs a separate
explicitly validated request.
"""
from __future__ import annotations

import requests
from urllib.parse import urlsplit


def validate_https_url(url: str, allowed_hosts: tuple[str, ...]) -> tuple[str, str]:
    """Return (host, request_target) only for HTTPS URLs on an explicit allowlist."""
    parsed = urlsplit(url)
    if parsed.scheme.lower() != "https":
        raise ValueError("outbound URL must use HTTPS")
    if not parsed.hostname or parsed.username or parsed.password:
        raise ValueError("outbound URL must have a host and no embedded credentials")
    if parsed.port not in (None, 443):
        raise ValueError("outbound URL must use the standard HTTPS port")
    if parsed.fragment:
        raise ValueError("outbound URL fragments are not sent to the server")

    host = parsed.hostname.lower().rstrip(".")
    allowed = False
    for pattern in allowed_hosts:
        rule = pattern.lower().rstrip(".")
        if rule.startswith("*."):
            suffix = rule[1:]
            if host.endswith(suffix) and host != suffix[1:]:
                allowed = True
                break
        elif host == rule:
            allowed = True
            break
    if not allowed:
        raise ValueError(f"outbound host is not allowlisted: {host}")

    target = parsed.path or "/"
    if parsed.query:
        target += "?" + parsed.query
    return host, target


def request_https(
    url: str,
    *,
    allowed_hosts: tuple[str, ...],
    method: str = "GET",
    headers: dict[str, str] | None = None,
    body: bytes | None = None,
    timeout: int = 20,
) -> tuple[int, bytes, dict[str, str]]:
    """Make one HTTPS request to an allowlisted host; return status, body, headers."""
    validate_https_url(url, allowed_hosts)
    # No ambient proxy settings or redirect following: credentials and request
    # bodies stay on the explicitly validated origin.
    with requests.Session() as session:
        session.trust_env = False
        response = session.request(
            method,
            url,
            headers=headers or {},
            data=body,
            timeout=timeout,
            verify=True,
            allow_redirects=False,
        )
        return (
            response.status_code,
            response.content,
            {k.lower(): v for k, v in response.headers.items()},
        )
