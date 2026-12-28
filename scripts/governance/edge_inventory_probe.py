#!/usr/bin/env python3
"""
Probe live edge-function deployment statuses (verify vs missing).
Writes governance/edge_inventory.json.
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path
from urllib.parse import urljoin

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

ROOT = SCRIPT_DIR.parent.parent

def _try(url: str, key: str):
    from safe_http import request_https
    try:
        status, _body, _headers = request_https(url, allowed_hosts=("kgsgqvatyleetyquffya.supabase.co",))
        return status
    except Exception as e:
        return getattr(e, "status", getattr(e, "code", -1))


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
    from safe_http import request_https
    base, key = self_calibrate()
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
        if base and key:
            try:
                code, _body, _headers = request_https(
                    f"{base}/functions/v1/{fn}",
                    method="OPTIONS",
                    headers={"Authorization": f"Bearer {key}"},
                    timeout=20,
                    allowed_hosts=("kgsgqvatyleetyquffya.supabase.co",),
                )
            except Exception as e:
                code = getattr(e, "status", -1)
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
    from safe_http import request_https
    try:
        status, html_bytes, _headers = request_https(
            url, timeout=30, allowed_hosts=("app.avenize.com",)
        )
        if status != 200:
            return ("", "")
        html = html_bytes.decode("utf-8", errors="replace")
        assets = re.findall(r'src="([^"]+\.js)"', html)
        for n in assets[:50]:
            asset_url = urljoin(url.rstrip("/") + "/", n)
            asset_status, asset_bytes, _asset_headers = request_https(
                asset_url, timeout=30, allowed_hosts=("app.avenize.com",)
            )
            if asset_status != 200:
                continue
            data = asset_bytes.decode("utf-8", errors="replace")
            u = re.search(r"https://([a-z0-9]+)\.supabase\.co", data)
            k = re.search(r"sb_publishable_[A-Za-z0-9]+", data)
            if u and k:
                return (f"https://{u.group(1)}.supabase.co", k.group(0))
        return ("", "")
    except Exception:
        return ("", "")


def self_calibrate():
    deployed_url = "https://app.avenize.com"
    return parse_deployed(deployed_url)


def main() -> int:
    res = probe()
    LIVE_PLAN.write_text(json.dumps(res, indent=2))
    print(json.dumps(res, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
