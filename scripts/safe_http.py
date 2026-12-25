"""Allowlisted HTTPS requests for production governance probes.

All dynamic destinations are restricted to Avenize-owned hosts, Supabase
project/API hosts, or the configured preview domains. Redirects may not change
origin. This prevents file://, localhost, IP-literal and cross-host SSRF paths.
"""
from __future__ import annotations

import ipaddress
from urllib.parse import urljoin, urlsplit
from urllib.request import HTTPRedirectHandler, Request, build_opener

EXACT_HOSTS = {"app.avenize.com", "avenize.com", "api.supabase.com"}
ALLOWED_SUFFIXES = (".supabase.co", ".vercel.app", ".pages.dev")


def validate_https_url(raw: str):
    parsed = urlsplit(str(raw))
    if parsed.scheme.lower() != "https" or not parsed.hostname:
        raise ValueError("Only absolute HTTPS URLs are permitted")
    if parsed.username or parsed.password:
        raise ValueError("URL user information is not permitted")
    try:
        if parsed.port not in (None, 443):
            raise ValueError("Non-standard URL ports are not permitted")
    except ValueError as exc:
        raise ValueError("Invalid URL port") from exc
    host = parsed.hostname.lower().rstrip(".")
    try:
        ipaddress.ip_address(host)
        raise ValueError("IP-literal destinations are not permitted")
    except ValueError:
        if host in EXACT_HOSTS or any(host.endswith(suffix) for suffix in ALLOWED_SUFFIXES):
            return parsed
        raise ValueError("Destination host is not on the governance probe allowlist")


def same_origin_url(base: str, candidate: str) -> str:
    origin = validate_https_url(base)
    resolved = urljoin(base.rstrip("/") + "/", candidate)
    target = validate_https_url(resolved)
    if target.hostname != origin.hostname or target.port != origin.port:
        raise ValueError("Asset URL must remain on the original HTTPS host")
    return resolved


class _SameHostRedirect(HTTPRedirectHandler):
    def __init__(self, origin_host: str):
        super().__init__()
        self.origin_host = origin_host

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        target = validate_https_url(newurl)
        if target.hostname != self.origin_host:
            raise ValueError("Cross-host redirect blocked")
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def safe_urlopen(request_or_url, timeout: int = 20):
    raw = request_or_url.full_url if isinstance(request_or_url, Request) else str(request_or_url)
    origin = validate_https_url(raw)
    opener = build_opener(_SameHostRedirect(origin.hostname))
    return opener.open(request_or_url, timeout=timeout)
