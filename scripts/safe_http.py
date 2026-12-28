"""Allowlisted HTTPS HTTP client for release/security probes.

All outbound probe requests are restricted to explicitly trusted hosts. Redirects
are followed only when the destination remains inside the same allowlist.
"""
from __future__ import annotations

from urllib.parse import urlsplit
from urllib.request import HTTPRedirectHandler, Request, build_opener

_LOOPBACK_HOSTS = {"localhost", "127.0.0.1", "::1"}


def validate_probe_url(
    url: str,
    *,
    allowed_hosts: tuple[str, ...] = (),
    allowed_host_suffixes: tuple[str, ...] = ("supabase.co",),
    allow_loopback_http: bool = False,
) -> None:
    parsed = urlsplit(url)
    host = (parsed.hostname or "").lower()
    if not host or parsed.username is not None or parsed.password is not None:
        raise ValueError("probe URL must contain a host and no embedded credentials")

    local_http = (
        allow_loopback_http
        and parsed.scheme == "http"
        and host in _LOOPBACK_HOSTS
        and parsed.port == 54321
    )
    if parsed.scheme != "https" and not local_http:
        raise ValueError("probe URL must use HTTPS (HTTP is allowed only for local Supabase)")
    if parsed.port not in (None, 443) and not local_http:
        raise ValueError("probe URL uses a non-standard port")

    exact = {value.lower() for value in allowed_hosts}
    suffixes = {value.lower().lstrip(".") for value in allowed_host_suffixes}
    if host not in exact and not any(host == suffix or host.endswith("." + suffix) for suffix in suffixes):
        raise ValueError(f"probe host is outside the allowlist: {host}")
    if parsed.fragment:
        raise ValueError("probe URL fragments are not allowed")


class _AllowlistedRedirectHandler(HTTPRedirectHandler):
    def __init__(self, *, allowed_hosts: tuple[str, ...], allowed_host_suffixes: tuple[str, ...], allow_loopback_http: bool):
        super().__init__()
        self.allowed_hosts = allowed_hosts
        self.allowed_host_suffixes = allowed_host_suffixes
        self.allow_loopback_http = allow_loopback_http

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        validate_probe_url(
            newurl,
            allowed_hosts=self.allowed_hosts,
            allowed_host_suffixes=self.allowed_host_suffixes,
            allow_loopback_http=self.allow_loopback_http,
        )
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def safe_urlopen(
    request: str | Request,
    *,
    timeout: int = 20,
    allowed_hosts: tuple[str, ...] = (),
    allowed_host_suffixes: tuple[str, ...] = ("supabase.co",),
    allow_loopback_http: bool = False,
):
    """Open a validated probe URL; redirects cannot escape its host allowlist."""
    url = request.full_url if isinstance(request, Request) else str(request)
    validate_probe_url(
        url,
        allowed_hosts=allowed_hosts,
        allowed_host_suffixes=allowed_host_suffixes,
        allow_loopback_http=allow_loopback_http,
    )
    opener = build_opener(
        _AllowlistedRedirectHandler(
            allowed_hosts=allowed_hosts,
            allowed_host_suffixes=allowed_host_suffixes,
            allow_loopback_http=allow_loopback_http,
        )
    )
    # nosemgrep: python.lang.security.audit.dynamic-urllib-use-detected -- URL and every redirect are validated against an explicit HTTPS host allowlist.
    return opener.open(request, timeout=timeout)
