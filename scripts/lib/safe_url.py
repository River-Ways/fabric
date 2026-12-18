"""Outbound URL guard for operator-run verification scripts.

Every caller here builds a URL from environment configuration. Without a
scheme check, a mistyped value such as ``file:///etc/passwd`` makes the script
read a local file and print it into a report. Restrict to HTTP(S) and require a
host before any request is opened.
"""
from __future__ import annotations

from urllib.parse import urlparse

_ALLOWED_SCHEMES = frozenset({"http", "https"})


def require_http_url(url: str) -> str:
    """Return ``url`` unchanged when it is an HTTP(S) URL with a host."""
    parsed = urlparse(url)
    if parsed.scheme not in _ALLOWED_SCHEMES:
        raise ValueError(f"refusing non-HTTP(S) URL scheme: {parsed.scheme or '(none)'}")
    if not parsed.netloc:
        raise ValueError("refusing URL without a host")
    return url
