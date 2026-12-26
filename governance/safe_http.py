"""Allow-listed HTTPS transport for security-sensitive verification scripts."""
from __future__ import annotations

import ipaddress
import urllib.request
from urllib.parse import SplitResult, urlsplit


def validate_https_url(url: str, allowed_hosts: tuple[str, ...] | list[str]) -> SplitResult:
    """Validate an absolute HTTPS URL and return its parsed URL components."""
    if not isinstance(url, str) or not url:
        raise ValueError("URL must be a non-empty string")
    try:
        parsed = urlsplit(url)
        hostname = (parsed.hostname or "").rstrip(".").lower()
        port = parsed.port
    except ValueError as exc:
        raise ValueError("URL is malformed") from exc

    if parsed.scheme.lower() != "https":
        raise ValueError("URL must use HTTPS")
    if not hostname or parsed.username is not None or parsed.password is not None:
        raise ValueError("URL must have a hostname and must not contain credentials")
    if port not in (None, 443):
        raise ValueError("URL must use the standard HTTPS port")
    if parsed.fragment:
        raise ValueError("URL fragments are not allowed")
    try:
        ipaddress.ip_address(hostname)
    except ValueError:
        pass
    else:
        raise ValueError("IP-literal hosts are not allowed")

    permitted = tuple(str(item).strip().lower().lstrip(".").rstrip(".") for item in allowed_hosts)
    if not any(hostname == suffix or hostname.endswith("." + suffix) for suffix in permitted if suffix):
        raise ValueError(f"Host '{hostname}' is not in the allowed host list")
    return parsed


class _AllowlistedRedirectHandler(urllib.request.HTTPRedirectHandler):
    def __init__(self, allowed_hosts: tuple[str, ...] | list[str], expected_host: str | None):
        super().__init__()
        self.allowed_hosts = tuple(allowed_hosts)
        self.expected_host = expected_host.lower() if expected_host else None

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        parsed = validate_https_url(newurl, self.allowed_hosts)
        if self.expected_host and parsed.hostname != self.expected_host:
            raise ValueError("Redirect target does not match the expected host")
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def safe_urlopen(
    request,
    *,
    allowed_hosts: tuple[str, ...] | list[str],
    timeout: float = 20,
    expected_host: str | None = None,
):
    """Open an approved HTTPS URL; validate every redirect before following it."""
    url = request.full_url if hasattr(request, "full_url") else str(request)
    parsed = validate_https_url(url, allowed_hosts)
    if expected_host and parsed.hostname != expected_host.lower():
        raise ValueError("Request host does not match the expected host")
    opener = urllib.request.build_opener(_AllowlistedRedirectHandler(allowed_hosts, expected_host))
    return opener.open(request, timeout=timeout)
