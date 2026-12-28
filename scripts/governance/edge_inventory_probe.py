#!/usr/bin/env python3
"""
Probe live edge-function deployment statuses (verify vs missing).
Writes governance/edge_inventory.json.
"""
from __future__ import annotations

import json
import re
import sys
import urllib.parse
import urllib.request
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from security.safe_http import validate_avenize_asset_url, validate_supabase_base

ROOT = Path(__file__).resolve().parent.parent.parent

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
    base = validate_supabase_base(base or "") or ""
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
        if not re.fullmatch(r"[a-z0-9-]+", fn):
            results["probe_failed"].append(fn)
            continue
        if base and key:
            req = urllib.request.Request(f"{base}/functions/v1/{fn}", method="OPTIONS")
            req.add_header("Authorization", f"Bearer {key}")
            try:
                code = urllib.request.urlopen(req, timeout=20).status  # nosemgrep: python.lang.security.audit.dynamic-urllib-use-detected.dynamic-urllib-use-detected — base and function name are validated before this request.
            except Exception as e:
                code = getattr(e, "status", getattr(e, "code", -1))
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
        safe_page = validate_avenize_asset_url(url)
        if not safe_page:
            return ("", "")
        html = urllib.request.urlopen(safe_page, timeout=30).read().decode()  # nosemgrep: python.lang.security.audit.dynamic-urllib-use-detected.dynamic-urllib-use-detected — safe_page is restricted to the HTTPS Avenize origin.
        assets = re.findall(r'src="([^"]+\.js)"', html)
        for n in assets[:50]:
            asset_url = urllib.parse.urljoin(safe_page, n)
            safe_asset = validate_avenize_asset_url(asset_url)
            if not safe_asset:
                continue
            data = urllib.request.urlopen(safe_asset, timeout=30).read().decode()  # nosemgrep: python.lang.security.audit.dynamic-urllib-use-detected.dynamic-urllib-use-detected — safe_asset is restricted to the HTTPS Avenize origin.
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
