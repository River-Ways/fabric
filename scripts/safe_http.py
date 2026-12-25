"""Strict outbound HTTP target validation for release/security probes.

These probes only contact Avenize's production host or Supabase HTTPS APIs.
Rejecting other schemes/hosts prevents file:// reads and arbitrary-host SSRF.
Redirects are disabled so an allowlisted origin cannot bounce a probe elsewhere.
"""
from __future__ import annotations

from urllib.parse import urlsplit
from urllib.request import HTTPRedirectHandler, Request, build_opener


def validate_https_target(
    target: str | Request,
    *,
    allowed_hosts: tuple[str, ...] = (),
    allowed_suffixes: tuple[str, ...] = (),
) -> str:
    url = target.full_url if isinstance(target, Request) else str(target)
    parsed = urlsplit(url)
    try:
        port = parsed.port
    except ValueError as exc:
        raise ValueError("invalid outbound URL port") from exc

    if (
        parsed.scheme.lower() != "https"
        or not parsed.hostname
        or parsed.username is not None
        or parsed.password is not None
        or port not in (None, 443)
        or parsed.fragment
    ):
        raise ValueError("outbound probes require a credential-free HTTPS URL on port 443")

    hostname = parsed.hostname.lower().rstrip(".")
    exact = {host.lower().rstrip(".") for host in allowed_hosts}
    suffixes = {host.lower().lstrip(".").rstrip(".") for host in allowed_suffixes}
    if hostname not in exact and not any(
        hostname == suffix or hostname.endswith("." + suffix)
        for suffix in suffixes
    ):
        raise ValueError(f"outbound host is not allowlisted: {hostname}")
    return url


class _NoRedirectHandler(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        raise ValueError("outbound security probes do not follow redirects")


def safe_urlopen(
    target: str | Request,
    *,
    allowed_hosts: tuple[str, ...] = (),
    allowed_suffixes: tuple[str, ...] = (),
    timeout: int = 20,
):
    validate_https_target(
        target,
        allowed_hosts=allowed_hosts,
        allowed_suffixes=allowed_suffixes,
    )
    opener = build_opener(_NoRedirectHandler())
    # nosemgrep: python.lang.security.audit.dynamic-urllib-use-detected.dynamic-urllib-use-detected -- target scheme, credentials, port, and exact/suffix host allowlists are validated; redirects are explicitly disabled.
    return opener.open(target, timeout=timeout)
