"""Pin production probes to Avenize's known Supabase project before sending credentials."""
from __future__ import annotations

from urllib.parse import urlsplit
import sys


PRODUCTION_SUPABASE_HOST = "kgsgqvatyleetyquffya.supabase.co"
PRODUCTION_SUPABASE_URL = f"https://{PRODUCTION_SUPABASE_HOST}"


class ProductionTargetError(ValueError):
    """Raised when a production probe would send credentials to an untrusted host."""


def validate_production_supabase_url(value: object) -> str:
    """Return the canonical production URL or fail before any credential is used.

    The production verifiers may receive a service-role key from the environment.
    Never let an arbitrary SUPABASE_URL redirect that credential to another host.
    This repository's production project is pinned to its exact Supabase hostname;
    local/staging projects must use separate, non-production verification tools.
    """
    if not isinstance(value, str) or not value.strip():
        raise ProductionTargetError("SUPABASE_URL is missing")

    candidate = value.strip()
    try:
        parsed = urlsplit(candidate)
        port = parsed.port
    except ValueError as exc:
        raise ProductionTargetError("SUPABASE_URL is malformed") from exc

    if parsed.scheme.lower() != "https":
        raise ProductionTargetError("production probes require HTTPS")
    if not parsed.hostname or parsed.hostname.lower() != PRODUCTION_SUPABASE_HOST:
        raise ProductionTargetError(
            f"production probes are pinned to {PRODUCTION_SUPABASE_HOST}"
        )
    if parsed.username is not None or parsed.password is not None:
        raise ProductionTargetError("SUPABASE_URL must not contain user information")
    if port not in (None, 443):
        raise ProductionTargetError("SUPABASE_URL must use the default HTTPS port")
    if parsed.path not in ("", "/") or parsed.query or parsed.fragment:
        raise ProductionTargetError("SUPABASE_URL must not contain a path, query, or fragment")

    return PRODUCTION_SUPABASE_URL

if __name__ == "__main__":
    try:
        print(validate_production_supabase_url(sys.argv[1] if len(sys.argv) > 1 else ""))
    except ProductionTargetError as exc:
        print(f"ERROR: refusing production probe target: {exc}", file=sys.stderr)
        raise SystemExit(2)
