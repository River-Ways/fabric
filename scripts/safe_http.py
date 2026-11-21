from __future__ import annotations

import ipaddress
from urllib.parse import urlsplit
from urllib.request import Request, urlopen


_LOCAL_HTTP_HOSTS = {"localhost", "127.0.0.1", "::1"}


def validate_http_url(raw_url: str) -> str:
    """Allow HTTPS public endpoints and HTTP only for local test services."""
    try:
        parsed = urlsplit(raw_url)
        host = (parsed.hostname or "").lower().rstrip(".")
        port = parsed.port
    except ValueError as exc:
        raise ValueError("Invalid HTTP URL") from exc

    if parsed.scheme not in {"https", "http"} or not host or parsed.username or parsed.password:
        raise ValueError("Only credential-free HTTP(S) URLs are allowed")
    if parsed.scheme == "http":
        if host not in _LOCAL_HTTP_HOSTS:
            raise ValueError("Unencrypted HTTP is allowed only for local test services")
    elif port not in {None, 443}:
        raise ValueError("HTTPS requests must use the default port")

    if host not in _LOCAL_HTTP_HOSTS:
        if host.endswith((".localhost", ".local", ".internal")):
            raise ValueError("Local or internal hostnames are not allowed")
        try:
            address = ipaddress.ip_address(host)
        except ValueError:
            address = None
        if address is not None and not address.is_global:
            raise ValueError("Non-public IP addresses are not allowed")

    return raw_url


def safe_urlopen(request: str | Request, timeout: float = 20):
    """Open only validated HTTPS endpoints (or loopback HTTP in local tests)."""
    raw_url = request.full_url if isinstance(request, Request) else str(request)
    validate_http_url(raw_url)
    # nosemgrep: python.lang.security.audit.dynamic-urllib-use-detected.dynamic-urllib-use-detected -- URL scheme, authority, userinfo, port, and non-public IPs are validated above.
    return urlopen(request, timeout=timeout)
