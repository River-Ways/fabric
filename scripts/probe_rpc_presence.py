#!/usr/bin/env python3
"""Report whether an RPC exists in the live PostgREST schema cache.

Calling an RPC with an empty JSON body returns PGRST202 ("no matches ... schema
cache") for a function that EXISTS but requires arguments, so an empty-body
probe cannot tell "missing" from "needs arguments" — it reports both as missing.
That produced false failures against a healthy database.

The contract manifest already records each function's real parameter list, so
building the probe body from those parameter names lets PostgREST resolve the
function and answer with a permission/validation status instead of PGRST202.

Usage: probe_rpc_presence.py <rpc-name>
Exit:  0 present | 1 missing | 2 unknown (no contract entry / no response)
       3 drift (exists under a different signature than the manifest records)
Prints a single word: PRESENT | MISSING | UNKNOWN | DRIFT
"""
import json
import pathlib
import re
import sys
from safe_http import request_https, validate_supabase_base

ROOT = pathlib.Path(__file__).resolve().parent.parent
CONTRACT = ROOT / "supabase" / "contract" / "production_contract.json"

# A function whose parameter list is known but whose name never appears here is
# a manifest gap, not proof of absence — report UNKNOWN so the gate can say so.
MISSING_MARKERS = ("pgrst202", "no matches")


def signature_body(signature: str) -> dict:
    body: dict = {}
    # Split on commas that are not inside parentheses (DEFAULT expressions).
    for part in re.split(r",(?![^()]*\))", signature or ""):
        match = re.match(r"\s*([A-Za-z_][A-Za-z0-9_]*)", part)
        if match:
            body[match.group(1)] = None
    return body


def load_signatures(name: str):
    contract = json.loads(CONTRACT.read_text(encoding="utf-8"))
    for obj in contract.get("objects", []):
        if obj.get("kind") == "function" and obj.get("name") == name:
            return obj.get("signatures") or [""]
    return None


def probe(base: str, key: str, name: str, payload: dict) -> tuple[int, str]:
    if not re.fullmatch(r"[a-zA-Z_][a-zA-Z0-9_]{0,127}", name):
        return 0, ""
    try:
        safe_base, host = validate_supabase_base(base)
        status, _, body = request_https(
            f"{safe_base}/rest/v1/rpc/{name}",
            allowed_hosts={host},
            method="POST",
            body=json.dumps(payload).encode("utf-8"),
            headers={
                "apikey": key,
                "Authorization": f"Bearer {key}",
                "Content-Type": "application/json",
            },
            timeout=20,
        )
        return status, body
    except Exception:
        return 0, ""


def main() -> int:
    if len(sys.argv) < 2:
        print("UNKNOWN")
        return 2
    name = sys.argv[1]
    base = (sys.argv[2] if len(sys.argv) > 2 else "").rstrip("/")
    key = sys.argv[3] if len(sys.argv) > 3 else ""
    if not base or not key or not re.fullmatch(r"[a-zA-Z_][a-zA-Z0-9_]{0,127}", name):
        print("UNKNOWN")
        return 2
    try:
        base, _ = validate_supabase_base(base)
    except ValueError:
        print("UNKNOWN")
        return 2

    signatures = load_signatures(name)
    if not signatures:
        print("UNKNOWN")
        return 2

    saw_response = False
    live_params = None
    for signature in signatures:
        code, body = probe(base, key, name, signature_body(signature))
        if code == 0:
            continue
        saw_response = True
        lower = body.lower()
        if any(marker in lower for marker in MISSING_MARKERS):
            # PGRST202 carries a `hint` naming a near-match. When it names THIS
            # function, the function exists under a DIFFERENT signature than the
            # manifest recorded. That is drift, not absence — reporting MISSING
            # here would contradict verify_production_contract.py, which treats
            # the same hint as PRESENT.
            hint = re.search(r'"hint"\s*:\s*"[^"]*?public\.' + re.escape(name) + r'\s*\(([^)]*)\)', body)
            if hint:
                live_params = hint.group(1).strip()
            continue
        # PostgREST resolved the function and began processing it. RLS denial,
        # argument validation and business-rule errors all prove it exists.
        print("PRESENT")
        return 0

    if live_params is not None:
        # Exists, but under no recorded signature.
        print("DRIFT")
        return 3
    if not saw_response:
        print("UNKNOWN")
        return 2
    print("MISSING")
    return 1


if __name__ == "__main__":
    sys.exit(main())