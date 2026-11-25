#!/usr/bin/env python3
"""verify_confidentiality_posture.py — production RLS evidence for the
recipient/channel-scoped confidentiality contract.

WHY THIS EXISTS
`verify_production_contract.py` probes objects and `verify_production_columns.py`
probes columns. Neither can see a row-level policy, so a change that only alters
a policy is invisible to the live toolchain. The recorded production evidence
for `copilot_messages` confidentiality was "anon read DENIED (42501)" — a
privilege-layer answer returned before any policy is consulted, which reads the
same with the defect present (CL-45). This script closes that gap by asking the
database directly via `public.confidentiality_posture()`, a service-role-only,
read-only posture reporter.

VERDICT DISCIPLINE (never a false green)
  PASS  posture() ran and reported no violations.
  FAIL  posture() ran and reported violations — a real, measured relaxation.
  WARN  the check could not be completed: no service-role key, RPC not applied
        yet, or an unreadable response. A WARN is never a PASS; the caller
        decides (verify-production.sh exits non-zero on WARN unless
        --allow-unconfirmed).

    python3 scripts/verify_confidentiality_posture.py
    python3 scripts/verify_confidentiality_posture.py --json out.json
"""
from __future__ import annotations

import argparse
import json
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RPC = "confidentiality_posture"

PASS, FAIL, WARN = "PASS", "FAIL", "WARN"


def _base_url() -> str:
    for var in ("SUPABASE_URL", "VITE_SUPABASE_URL"):
        val = os.environ.get(var, "").strip()
        if val:
            return val.rstrip("/")
    return ""


def _service_key() -> str:
    # Deliberately service-role only: the RPC is REVOKEd from anon/authenticated,
    # because reading a policy is a privileged operation. An anon key here would
    # produce a permission error that must NOT be mistaken for a clean posture.
    for var in ("SUPABASE_SERVICE_ROLE_KEY", "SUPABASE_SERVICE_KEY"):
        val = os.environ.get(var, "").strip()
        if val:
            return val
    return ""


def call_posture(base: str, key: str) -> tuple[str, object]:
    """Return (verdict, detail). Never raises."""
    req = urllib.request.Request(
        f"{base}/rest/v1/rpc/{RPC}",
        data=b"{}",
        headers={
            "apikey": key,
            "Authorization": f"Bearer {key}",
            "Content-Type": "application/json",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            body = resp.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as exc:
        body = exc.read().decode("utf-8", "replace")
        # PGRST202 / "no matches" => the RPC is not applied yet. Not confirmable.
        if "no matches" in body or "PGRST202" in body or exc.code == 404:
            return WARN, {"reason": f"{RPC}() not present in the live schema", "body": body[:400]}
        # 401/403 with a service key would mean the key is wrong or lacks the role.
        return WARN, {"reason": f"HTTP {exc.code} calling {RPC}()", "body": body[:400]}
    except Exception as exc:  # noqa: BLE001 - a probe must never crash the gate
        return WARN, {"reason": f"{type(exc).__name__} calling {RPC}()", "body": str(exc)[:400]}

    try:
        payload = json.loads(body)
    except json.JSONDecodeError:
        return WARN, {"reason": "unparseable response", "body": body[:400]}

    # PostgREST may wrap a scalar jsonb return in a single-element array.
    if isinstance(payload, list) and len(payload) == 1:
        payload = payload[0]
    if not isinstance(payload, dict):
        return WARN, {"reason": "unexpected response shape", "body": body[:400]}

    return (PASS if payload.get("passed") else FAIL), payload


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--json", dest="json_path", default="")
    args = ap.parse_args()

    base, key = _base_url(), _service_key()

    if not base:
        verdict, detail = WARN, {"reason": "SUPABASE_URL/VITE_SUPABASE_URL not set"}
    elif not key:
        verdict, detail = WARN, {"reason": "SUPABASE_SERVICE_ROLE_KEY not set (posture() is service-role only)"}
    else:
        verdict, detail = call_posture(base, key)

    print(f"confidentiality posture: {verdict}")
    if verdict == FAIL:
        for v in detail.get("violations", []):
            print(f"  VIOLATION: {v}")
    elif verdict == WARN:
        print(f"  not confirmable: {detail.get('reason', 'unknown')}")
    else:
        tables = detail.get("checked_tables", [])
        print(f"  {len(tables)} tables verified: {', '.join(tables)}")

    if args.json_path:
        out = Path(args.json_path)
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(json.dumps({"verdict": verdict, "detail": detail}, indent=2), encoding="utf-8")

    return {PASS: 0, FAIL: 1, WARN: 2}[verdict]


if __name__ == "__main__":
    sys.exit(main())
