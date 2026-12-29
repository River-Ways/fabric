"""Strict URL allowlists for read-only Avenize governance probes."""
from __future__ import annotations

import re
from urllib.parse import urlsplit, urlunsplit

_SUPABASE_HOST = re.compile(r"^[a-z0-9-]+\.supabase\.co$", re.IGNORECASE)


def validate_supabase_base(value: str) -> str | None:
    try:
        parsed = urlsplit(value)
        if (
            parsed.scheme != "https"
            or not parsed.hostname
            or not _SUPABASE_HOST.fullmatch(parsed.hostname)
            or parsed.username
            or parsed.password
            or parsed.port not in (None, 443)
            or parsed.path not in ("", "/")
            or parsed.query
            or parsed.fragment
        ):
            return None
        return f"https://{parsed.hostname.lower()}"
    except ValueError:
        return None


def validate_supabase_request_url(value: str, allowed_prefixes: tuple[str, ...]) -> str | None:
    try:
        parsed = urlsplit(value)
        base = validate_supabase_base(urlunsplit((parsed.scheme, parsed.netloc, "", "", "")))
        if (
            not base
            or not parsed.path.startswith(allowed_prefixes)
            or "\\" in parsed.path
            or any(part == ".." for part in parsed.path.split("/"))
        ):
            return None
        return urlunsplit(("https", parsed.netloc, parsed.path, parsed.query, ""))
    except ValueError:
        return None


def validate_supabase_management_url(value: str) -> str | None:
    try:
        parsed = urlsplit(value)
        if (
            parsed.scheme != "https"
            or parsed.hostname != "api.supabase.com"
            or parsed.username
            or parsed.password
            or parsed.port not in (None, 443)
            or not parsed.path.startswith("/v1/projects/")
            or ".." in parsed.path.split("/")
            or parsed.fragment
        ):
            return None
        return urlunsplit(("https", "api.supabase.com", parsed.path, parsed.query, ""))
    except ValueError:
        return None


def validate_avenize_asset_url(value: str) -> str | None:
    try:
        parsed = urlsplit(value)
        if (
            parsed.scheme != "https"
            or parsed.hostname not in {"app.avenize.com", "avenize.com"}
            or parsed.username
            or parsed.password
            or parsed.port not in (None, 443)
            or parsed.fragment
        ):
            return None
        return urlunsplit(("https", parsed.netloc, parsed.path, parsed.query, ""))
    except ValueError:
        return None
