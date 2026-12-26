#!/usr/bin/env python3
"""
Probe live edge-function deployment statuses (verify vs missing).
Writes governance/edge_inventory.json.
"""
from __future__ import annotations

import http.client
import json
import re
import ssl
import urllib.parse
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
APP_HOST = "app.avenize.com"
SUPABASE_SUFFIX = ".supabase.co"


def _https_request(raw_url: str, allowed_host: str, *, method: str = "GET", headers: dict[str, str] | None = None) -> tuple[int, bytes]:
    """Perform one HTTPS request to an exact allowlisted host; never follow redirects."""
    parsed = urllib.parse.urlsplit(raw_url)
    host = (parsed.hostname or "").lower()
    if (
        parsed.scheme != "https"
        or host != allowed_host
        or parsed.username
        or parsed.password
        or parsed.port not in (None, 443)
    ):
        raise ValueError("URL is outside the HTTPS host allowlist")

    # nosemgrep: python.lang.security.audit.httpsconnection-detected.httpsconnection-detected -- explicit ssl.create_default_context() enforces CA and hostname verification; URL scheme/host are allowlisted above.
    connection = http.client.HTTPSConnection(host, timeout=30, context=ssl.create_default_context())
    try:
        path = urllib.parse.urlunsplit(("", "", parsed.path or "/", parsed.query, ""))
        connection.request(method, path, headers=headers or {})
        response = connection.getresponse()
        return response.status, response.read()
    finally:
        connection.close()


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
    manifest_path = ROOT / "supabase" / "constitution" / "edge-function-manifest.json"
    manifest_data = json.loads(manifest_path.read_text())
    manifest = manifest_data["directory"]
    manifest_frontend = manifest_data["frontend_referenced"]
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
        if not re.fullmatch(r"[a-z0-9-]{1,80}", fn):
            results["http"][fn] = -1
            results["probe_failed"].append(fn)
            continue
        if base and key:
            endpoint = f"{base}/functions/v1/{fn}"
            try:
                status, _ = _https_request(
                    endpoint,
                    urllib.parse.urlsplit(base).hostname or "",
                    method="OPTIONS",
                    headers={"Authorization": f"Bearer {key}"},
                )
                code = status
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
    try:
        status, raw_html = _https_request(url, APP_HOST)
        if status != 200:
            return ("", "")
        html = raw_html.decode("utf-8", errors="replace")
        assets = re.findall(r'src="([^"]+\.js)"', html)
        for asset in assets[:50]:
            asset_url = urllib.parse.urljoin(url, asset)
            status, raw_data = _https_request(asset_url, APP_HOST)
            if status != 200:
                continue
            data = raw_data.decode("utf-8", errors="replace")
            project = re.search(r"https://([a-z0-9]+)\.supabase\.co", data)
            publishable = re.search(r"sb_publishable_[A-Za-z0-9]+", data)
            if project and publishable:
                return (f"https://{project.group(1)}.supabase.co", publishable.group(0))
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
