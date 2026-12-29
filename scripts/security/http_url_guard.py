"""Strict URL validation for repository-owned Supabase governance probes.

These scripts may receive URLs from environment variables, manifests, or deployed
HTML. Restrict network destinations before urllib sees them: production Supabase
projects only, plus loopback HTTP for local development.
"""
from __future__ import annotations

import re
from urllib.parse import urljoin, urlsplit

_PROJECT_HOST = re.compile(r"^[a-z0-9]{20}\.supabase\.co$")
_PROJECT_REF = re.compile(r"^[a-z0-9]{20}$")
_LOOPBACK = {"localhost", "127.0.0.1", "::1"}
_API_PREFIXES = ("/rest/v1/", "/functions/v1/", "/auth/v1/", "/storage/v1/")


def validate_supabase_base(value: str) -> str:
    value = value.strip()
    try:
        parsed = urlsplit(value)
        host = (parsed.hostname or "").lower()
        port = parsed.port
    except ValueError as exc:
        raise ValueError("invalid Supabase URL") from exc
    if parsed.username or parsed.password or parsed.query or parsed.fragment:
        raise ValueError("Supabase URL must not contain credentials, query, or fragment")
    if parsed.scheme == "https":
        if not _PROJECT_HOST.fullmatch(host) or port not in (None, 443):
            raise ValueError("Supabase HTTPS host must be a project .supabase.co origin")
    elif parsed.scheme == "http" and host in _LOOPBACK and port is not None:
        pass
    else:
        raise ValueError("Supabase URL must use HTTPS or explicit loopback HTTP")
    return f"{parsed.scheme}://{parsed.netloc}".rstrip("/")


def validate_supabase_request_url(value: str) -> str:
    try:
        parsed = urlsplit(value)
        validate_supabase_base(f"{parsed.scheme}://{parsed.netloc}")
    except ValueError as exc:
        raise ValueError("request URL is not a trusted Supabase origin") from exc
    if parsed.fragment or not parsed.path.startswith(_API_PREFIXES):
        raise ValueError("request path is outside the supported Supabase API prefixes")
    return value


def validate_rpc_name(value: str) -> str:
    if not re.fullmatch(r"[a-z][a-z0-9_]*", value):
        raise ValueError("invalid RPC identifier")
    return value


def validate_project_ref(value: str) -> str:
    if not _PROJECT_REF.fullmatch(value):
        raise ValueError("invalid Supabase project reference")
    return value


def validate_public_site_url(value: str, expected_host: str) -> str:
    try:
        parsed = urlsplit(value)
        host = (parsed.hostname or "").lower()
        port = parsed.port
    except ValueError as exc:
        raise ValueError("invalid public site URL") from exc
    if (
        parsed.scheme != "https"
        or host != expected_host
        or port not in (None, 443)
        or parsed.username
        or parsed.password
        or parsed.fragment
    ):
        raise ValueError("public site URL is not the approved HTTPS origin")
    return value


def same_origin_https_asset_url(page_url: str, asset_reference: str) -> str:
    page = urlsplit(validate_public_site_url(page_url, "app.avenize.com"))
    candidate = urljoin(page_url.rstrip("/") + "/", asset_reference)
    parsed = urlsplit(candidate)
    if (
        parsed.scheme != "https"
        or (parsed.hostname or "").lower() != (page.hostname or "").lower()
        or parsed.port not in (None, 443)
        or parsed.username
        or parsed.password
        or parsed.fragment
    ):
        raise ValueError("asset URL must remain on the approved HTTPS page origin")
    return candidate
