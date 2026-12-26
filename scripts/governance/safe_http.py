"""HTTPS-only, host-allowlisted HTTP for repository governance probes."""
from __future__ import annotations

import ipaddress
from urllib.error import HTTPError
from urllib.parse import urlsplit
from urllib.request import HTTPRedirectHandler, Request, build_opener


def validate_https_url(url: str, allowed_hosts: tuple[str, ...]):
    try:
        parsed = urlsplit(url)
        host = (parsed.hostname or "").lower().rstrip(".")
        port = parsed.port
    except ValueError as exc:
        raise ValueError("invalid URL") from exc

    if parsed.scheme.lower() != "https" or not host or parsed.username or parsed.password:
        raise ValueError("only credential-free HTTPS URLs are allowed")
    if port not in (None, 443) or parsed.fragment:
        raise ValueError("non-standard ports and URL fragments are not allowed")
    try:
        ipaddress.ip_address(host)
    except ValueError:
        pass
    else:
        raise ValueError("IP-literal destinations are not allowed")

    if not any(host == allowed or host.endswith("." + allowed.lstrip(".")) for allowed in allowed_hosts):
        raise ValueError("destination host is not allowlisted")
    return parsed


class _SameHostRedirectHandler(HTTPRedirectHandler):
    def __init__(self, allowed_hosts: tuple[str, ...], original_host: str):
        super().__init__()
        self.allowed_hosts = allowed_hosts
        self.original_host = original_host.lower()

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        parsed = validate_https_url(newurl, self.allowed_hosts)
        if parsed.hostname.lower() != self.original_host:
            raise HTTPError(newurl, code, "cross-host redirect blocked", headers, fp)
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def safe_urlopen(
    request: Request | str,
    *,
    allowed_hosts: tuple[str, ...],
    timeout: int = 20,
    expected_host: str | None = None,
):
    if isinstance(request, str):
        request = Request(request)
    parsed = validate_https_url(request.full_url, allowed_hosts)
    if expected_host and parsed.hostname.lower() != expected_host.lower():
        raise ValueError("destination does not match the expected host")
    opener = build_opener(_SameHostRedirectHandler(allowed_hosts, parsed.hostname))
    return opener.open(request, timeout=timeout)
