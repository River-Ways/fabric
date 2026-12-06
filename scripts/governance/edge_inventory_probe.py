#!/usr/bin/env python3
"""
Probe live edge-function deployment statuses (verify vs missing).
Writes governance/edge_inventory.json.
"""
from __future__ import annotations

import sys
import json
import re
import urllib.parse
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / "scripts"))
from security.safe_http import request as safe_https_request
APP_HOST = "app.avenize.com"
SUPABASE_HOST_RE = re.compile(r"^[a-z0-9-]+\.supabase\.co$")


def _https_request(host: str, method: str, path: str, headers: dict[str, str] | None = None, timeout: int = 30):
    """Use the shared strict HTTPS client for an allowlisted host and path."""
    if not re.fullmatch(r"[a-z0-9.-]+", host) or not path.startswith("/") or path.startswith("//"):
        raise ValueError("Refusing an invalid HTTPS destination")
    status, _, body = safe_https_request(
        f"https://{host}{path}",
        method=method,
        headers=headers,
        timeout=timeout,
    )
    return status, body.encode("utf-8")


# Authoritative production dashboard inventory (user-verified Supabase dashboard
# for kgsgqvatyleetyquffya, 2026-08-25). A manifest-only probe reported
# 1 deployed / 11 missing precisely because it never probed these legacy names.
DASHBOARD_DEPLOYED = [
    "paystack-initialize",
    "paystack-webhook",
    "process-crm-activity",
    "refresh-deal-follow-through",
    "refresh-deal-risk",
    "send-welcome-email",
    "subscription-checkout",
]


def probe() -> dict:
    base, key = self_calibrate()
    parsed_base = urllib.parse.urlsplit(base)
    host = parsed_base.hostname or ""
    if parsed_base.scheme != "https" or not SUPABASE_HOST_RE.fullmatch(host) or parsed_base.path or parsed_base.query or parsed_base.fragment:
        base, key, host = "", "", ""
    manifest_path = ROOT / "supabase" / "constitution" / "edge-function-manifest.json"
    manifest = json.loads(manifest_path.read_text())["directory"]
    manifest_frontend = json.loads(manifest_path.read_text())["frontend_referenced"]
    universe = sorted(set(manifest) | set(DASHBOARD_DEPLOYED))
    results = {
        "deployed": [],
        "missing": [],
        "extra_deployed": [],
        "probe_failed": [],
        "http": {},
        "dashboard_verified": DASHBOARD_DEPLOYED,
        "frontend_referenced": manifest_frontend,
        "method": "OPTIONS only (POST is invalid: gateway returns 401 for both deployed and missing functions)",
    }
    for fn in universe:
        if host and key:
            try:
                code, _ = _https_request(
                    host,
                    "OPTIONS",
                    f"/functions/v1/{fn}",
                    {"Authorization": f"Bearer {key}"},
                    timeout=20,
                )
            except Exception as error:
                code = getattr(error, "status", getattr(error, "code", -1))
        else:
            code = -1
        results["http"][fn] = code
        if code in (404, -1):
            if fn in manifest:
                results["missing"].append(fn)
            else:
                results["probe_failed"].append(fn)
        elif fn in manifest:
            results["deployed"].append(fn)
        else:
            results["extra_deployed"].append(fn)
    return results


LIVE_PLAN = ROOT / "governance" / "edge_inventory.json"


def parse_deployed(url: str) -> tuple[str, str]:
    parsed = urllib.parse.urlsplit(url)
    if parsed.scheme != "https" or parsed.hostname != APP_HOST or parsed.path not in ("", "/") or parsed.query or parsed.fragment:
        return ("", "")
    try:
        _, html_bytes = _https_request(APP_HOST, "GET", "/", timeout=30)
        html = html_bytes.decode("utf-8", errors="replace")
        assets = re.findall(r"""src=["']([^"']+\.js)(?:\?[^"']*)?["']""", html)
        for asset in assets[:50]:
            asset_url = urllib.parse.urljoin(f"https://{APP_HOST}/", asset)
            asset_parts = urllib.parse.urlsplit(asset_url)
            if asset_parts.scheme != "https" or asset_parts.hostname != APP_HOST or not asset_parts.path.startswith("/"):
                continue
            _, data_bytes = _https_request(APP_HOST, "GET", asset_parts.path, timeout=30)
            data = data_bytes.decode("utf-8", errors="replace")
            project = re.search(r"https://([a-z0-9-]+)\.supabase\.co", data)
            publishable_key = re.search(r"sb_publishable_[A-Za-z0-9]+", data)
            if project and publishable_key:
                supabase_host = f"{project.group(1)}.supabase.co"
                if SUPABASE_HOST_RE.fullmatch(supabase_host):
                    return (f"https://{supabase_host}", publishable_key.group(0))
        return ("", "")
    except Exception:
        return ("", "")


def self_calibrate():
    return parse_deployed(f"https://{APP_HOST}/")


def main() -> int:
    res = probe()
    LIVE_PLAN.write_text(json.dumps(res, indent=2))
    print(json.dumps(res, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
