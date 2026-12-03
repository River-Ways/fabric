from __future__ import annotations

from urllib.parse import urlsplit
from urllib.request import Request, urlopen

_LOCAL_HOSTS = {"localhost", "127.0.0.1"}


def validate_http_url(
    url: str,
    *,
    allowed_hosts: set[str] | None = None,
    allowed_suffixes: tuple[str, ...] = (),
    allow_local: bool = False,
) -> str:
    """Allow only HTTPS URLs on explicit hosts/suffixes (or opted-in localhost)."""
    if not isinstance(url, str) or not url:
        raise ValueError("URL must be a non-empty string")
    parsed = urlsplit(url)
    host = (parsed.hostname or "").lower().rstrip(".")
    local_http = allow_local and parsed.scheme == "http" and host in _LOCAL_HOSTS
    if parsed.scheme != "https" and not local_http:
        raise ValueError("Only HTTPS URLs are allowed (HTTP is restricted to localhost)")
    if not host or parsed.username is not None or parsed.password is not None:
        raise ValueError("URL must have a host and must not contain credentials")
    if parsed.fragment:
        raise ValueError("URL fragments are not allowed")
    try:
        port = parsed.port
    except ValueError as exc:
        raise ValueError("Invalid URL port") from exc
    allowed_ports = (None, 443) if parsed.scheme == "https" else (None, 80, 54321)
    if port not in allowed_ports:
        raise ValueError("Non-standard URL ports are not allowed")

    exact = {h.lower().rstrip(".") for h in (allowed_hosts or set())}
    suffixes = tuple(s.lower().rstrip(".") for s in allowed_suffixes)
    if host not in exact and not any(host.endswith(suffix) for suffix in suffixes):
        if not (allow_local and host in _LOCAL_HOSTS):
            raise ValueError("URL host is not allowlisted")
    return url


def safe_urlopen(
    request: str | Request,
    *,
    timeout: int = 20,
    allowed_hosts: set[str] | None = None,
    allowed_suffixes: tuple[str, ...] = (),
    allow_local: bool = False,
):
    """Open a URL only after scheme, host, credential and port validation."""
    url = request.full_url if isinstance(request, Request) else request
    validate_http_url(
        url,
        allowed_hosts=allowed_hosts,
        allowed_suffixes=allowed_suffixes,
        allow_local=allow_local,
    )
    # nosemgrep: python.lang.security.audit.dynamic-urllib-use-detected.dynamic-urllib-use-detected -- validate_http_url rejects file://, credentials, non-allowlisted hosts and non-standard ports before this request is opened.
    return urlopen(request, timeout=timeout)
