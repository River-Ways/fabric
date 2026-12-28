"""Allowlisted HTTPS client for release-governance probes.

Only Avenize production origins, Supabase project hosts, and the Supabase
Management API are reachable. Redirect destinations are revalidated before
following them, preventing an approved origin from redirecting probes to
localhost, private services, or file URLs.
"""
from __future__ import annotations

from urllib.error import URLError
from urllib.parse import urlsplit
from urllib.request import HTTPRedirectHandler, Request, build_opener
import ipaddress


_ALLOWED_EXACT_HOSTS = frozenset({
    "api.supabase.com",
    "app.avenize.com",
    "avenize.com",
})


def _validate_https_target(value: str) -> None:
    parsed = urlsplit(value)
    if parsed.scheme.lower() != "https":
        raise ValueError("Governance probes only permit HTTPS URLs")
    if parsed.username or parsed.password:
        raise ValueError("Credentials embedded in probe URLs are forbidden")
    if parsed.port not in (None, 443):
        raise ValueError("Non-standard HTTPS ports are forbidden")
    host = (parsed.hostname or "").rstrip(".").lower()
    if not host:
        raise ValueError("Probe URL must include a hostname")
    try:
        ipaddress.ip_address(host)
    except ValueError:
        pass
    else:
        raise ValueError("IP-literal probe destinations are forbidden")
    if host not in _ALLOWED_EXACT_HOSTS and not host.endswith(".supabase.co"):
        raise ValueError(f"Probe destination is outside the Avenize/Supabase allowlist: {host}")


class _AllowlistedRedirectHandler(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        _validate_https_target(newurl)
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def safe_urlopen(url: str | Request, timeout: int = 20):
    target = url.full_url if isinstance(url, Request) else str(url)
    _validate_https_target(target)
    opener = build_opener(_AllowlistedRedirectHandler)
    # nosemgrep: python.lang.security.audit.dynamic-urllib-use-detected.dynamic-urllib-use-detected -- validated HTTPS origin allowlist plus redirect revalidation; see tests/test_security_http.py.
    return opener.open(url, timeout=timeout)
