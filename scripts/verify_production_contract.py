#!/usr/bin/env python3
"""Verify the live Supabase project against the generated production contract.

A zero-argument PostgREST probe is not a valid existence test for parameterized
RPCs. The generated contract contains function signatures, so this verifier
constructs a null-valued request with the correct argument names. That lets
PostgREST resolve the function without executing business logic successfully.
"""
import argparse
import json
import os
import re
import sys
import urllib.error
import urllib.request

HTTP_OPENER = urllib.request.build_opener(urllib.request.HTTPHandler(), urllib.request.HTTPSHandler())
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONTRACT_PATH = ROOT / "supabase" / "contract" / "production_contract.json"
_OPENAPI_CACHE = None


def request(url, key, method="GET", body=None, timeout=20):
    headers = {"apikey": key, "Accept": "application/json", "User-Agent": "AvenizeProductionVerification/1.0 (+https://avenize.com)"}
    if body is not None:
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(url, headers=headers, method=method, data=body)
    try:
        with HTTP_OPENER.open(req, timeout=timeout) as res:
            return res.status, res.read().decode("utf-8", errors="replace")
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode("utf-8", errors="replace")
    except OSError:
        return 0, ""


def openapi_has_rpc(base, name, key):
    global _OPENAPI_CACHE
    if _OPENAPI_CACHE is None:
        code, body = request(f"{base}/rest/v1/", key)
        if code != 200:
            return None
        try:
            _OPENAPI_CACHE = json.loads(body)
        except Exception:
            return None
    return f"/rpc/{name}" in ((_OPENAPI_CACHE or {}).get("paths", {}))


def signature_body(signature):
    """Turn 'p_id uuid, p_limit integer' into {'p_id': None, 'p_limit': None}."""
    if not signature or not signature.strip():
        return {}
    body = {}
    # Parameter names in generated Supabase signatures are unquoted identifiers.
    for part in signature.split(","):
        match = re.match(r"\s*([A-Za-z_][A-Za-z0-9_]*)", part)
        if match:
            body[match.group(1)] = None
    return body


def rpc_status(base, name, key, signatures, read_only=False, read_only_authoritative=False):
    """Return (exists, drift) for an RPC.

    exists: True | False | None (None = not confirmable without a service key).
    drift:  None, or a dict naming the manifest signature(s) and the live
            parameter list when the function exists under a DIFFERENT signature.

    A function that resolves under one of its recorded signatures is present and
    correct. A function that resolves under NO recorded signature but whose
    PGRST202 hint names itself exists with a different arity — that is
    signature drift, and it is reported rather than silently accepted. This
    matters because PostgREST resolves named arguments by name: a live overload
    whose parameter names are a subset of the canonical signature makes the
    frontend call fail with "not unique / could not choose a best candidate",
    which a presence-only check cannot see.
    """
    if read_only:
        # OpenAPI is fetched with GET. Do not POST even null-valued arguments:
        # a function with defaults could still execute a business mutation.
        confirmed = openapi_has_rpc(base, name, key)
        if confirmed is True:
            return True, None
        if confirmed is False and read_only_authoritative:
            return False, None
        return None, None

    candidates = signatures or [""]
    saw_schema_miss = False
    saw_known_signature = False
    live_params = None
    for signature in candidates:
        if (signature or "").strip():
            saw_known_signature = True
        payload = json.dumps(signature_body(signature)).encode("utf-8")
        code, body = request(f"{base}/rest/v1/rpc/{name}", key, "POST", payload)
        if code == 0:
            continue
        lower = body.lower()
        if code == 404 and "not found" in lower:
            return False, None
        # A non-schema error (400/401/403/409/500) means PostgREST resolved the
        # function and began processing it. Business/RLS validation is not a
        # schema-missing condition and must not be reported as missing.
        if '"pgrst202"' not in lower and not ("no matches" in lower and "schema cache" in lower):
            return True, None
        saw_schema_miss = True
        # PGRST202 carries a `hint` naming a near-match. When it names THIS
        # function, the function exists but under a different signature than the
        # manifest recorded. Only the `hint` field is consulted: the `message`
        # field always contains the requested name, so matching it would report
        # every miss as present.
        hint = re.search(r'"hint"\s*:\s*"[^"]*?public\.([a-zA-Z0-9_]+)\(([^)]*)\)', body)
        if hint and hint.group(1) == name:
            live_params = hint.group(2).strip()

    if live_params is not None:
        # Exists, but under no recorded signature.
        return True, {"manifest": [s for s in candidates if (s or "").strip()],
                      "live_params": live_params}

    # The OpenAPI surface can confirm the RPC when a service-role key is present.
    confirmed = openapi_has_rpc(base, name, key)
    if confirmed is True:
        return True, None
    if confirmed is False:
        return False, None
    # Every candidate resolved to "no matches in the schema cache" with no hint
    # naming this function — the authoritative absent-function signal. When the
    # probe body came from a canonical (non-empty) manifest signature, the
    # absence is confirmed: the parameter names PostgREST searched for are the
    # real ones. An unknown signature, or an unreachable endpoint, stays UNKNOWN.
    if saw_schema_miss and saw_known_signature:
        return False, None
    return None, None


def rpc_exists(base, name, key, signatures):
    """Back-compat wrapper: presence only, drift folded into the boolean."""
    exists, _drift = rpc_status(base, name, key, signatures)
    return exists


def table_exists(base, name, key):
    # The REST Data API probes only exposed schemas. Protected internal schemas
    # such as platform are intentionally not exposed; report them as unknown
    # rather than inventing a missing-object finding or probing an invalid URL.
    if "." in name and name.split(".", 1)[0].lower() != "public":
        return None
    code, _ = request(f"{base}/rest/v1/{name}?limit=0", key, "HEAD")
    if code == 0:
        return None
    if code == 404:
        return False
    return True


def edge_exists(base, name, key):
    code, _ = request(f"{base}/functions/v1/{name}", key, "OPTIONS")
    return code not in (0, 404)


def browser_preflight_ok(base, name, key, origin="https://app.avenize.com"):
    """A browser calls an edge function cross-origin, so it must pass a CORS
    preflight. `edge_exists` cannot see this: it treats any non-404 as deployed,
    and a 405 (no OPTIONS handler) does NOT prove reachability from the app.
    Returns (verdict, http); verdict is True/False or None when unjudgeable."""
    url = f"{base}/functions/v1/{name}"
    req = urllib.request.Request(url, method="OPTIONS", headers={
        "apikey": key,
        "Origin": origin,
        "Access-Control-Request-Method": "POST",
        "Access-Control-Request-Headers": "authorization,content-type,apikey,x-client-info",
        "User-Agent": "AvenizeProductionVerification/1.0 (+https://avenize.com)",
    })
    try:
        with HTTP_OPENER.open(req, timeout=20) as res:
            code, acao = res.status, res.headers.get("Access-Control-Allow-Origin")
    except urllib.error.HTTPError as e:
        code, acao = e.code, e.headers.get("Access-Control-Allow-Origin")
    except OSError:
        return None, 0
    if code in (0, 404):
        return None, code
    return (code in (200, 204) and bool(acao)), code


# An RPC reached only from an edge function is invisible to a frontend sweep.
# `export-business-data` calls `can_export_business_data`, which the browser
# never touches, so the RPC could be absent from production with every gate
# green. Collect the RPC names the edge functions actually call.
RE_EDGE_RPC = re.compile(r"\.rpc\(\s*[\"']([a-zA-Z_][a-zA-Z0-9_]*)[\"']")
RE_EDGE_RPC_TAGGED = re.compile(r"rpc\(\s*[\"']([a-zA-Z_][a-zA-Z0-9_]*)[\"']\s*,")
FUNCTIONS_DIR = ROOT / "supabase" / "functions"


def backend_referenced_rpcs():
    names = set()
    if not FUNCTIONS_DIR.is_dir():
        return names
    for path in FUNCTIONS_DIR.rglob("*.ts"):
        try:
            text = path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        names.update(RE_EDGE_RPC.findall(text))
        names.update(RE_EDGE_RPC_TAGGED.findall(text))
    return names


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--json", dest="json_out", default=str(ROOT / "supabase" / "contract" / "verification_report.json"))
    parser.add_argument("--frontend-only", action="store_true")
    # Edge functions reach RPCs the browser never calls (e.g. can_export_business_data).
    # A frontend-only sweep cannot see those, so a backend-only RPC could be missing
    # from production while every gate reported green.
    parser.add_argument("--include-backend", action="store_true",
                        help="also check RPCs referenced only by edge functions")
    parser.add_argument("--read-only", action="store_true",
                        help="use GET/HEAD/OPTIONS only; RPC presence is checked through the OpenAPI GET surface")
    args = parser.parse_args()

    base = (os.environ.get("SUPABASE_URL") or os.environ.get("VITE_SUPABASE_URL") or "").rstrip("/")
    service_key = os.environ.get("SUPABASE_SERVICE_ROLE_KEY")
    key = service_key or os.environ.get("SUPABASE_KEY") or os.environ.get("SUPABASE_ANON_KEY") or os.environ.get("VITE_SUPABASE_ANON_KEY") or ""
    if not base or not key:
        print("ERROR: set SUPABASE_URL and SUPABASE_KEY (or SUPABASE_SERVICE_ROLE_KEY)", file=sys.stderr)
        return 2

    contract = json.loads(CONTRACT_PATH.read_text(encoding="utf-8"))
    objects = contract.get("objects", [])
    if args.frontend_only:
        objects = [o for o in objects if o.get("frontend_referenced")]
    if args.include_backend:
        backend_rpcs = backend_referenced_rpcs()
        for obj in objects:
            if obj.get("kind") == "function" and obj.get("name") in backend_rpcs:
                obj["backend_referenced"] = True
        objects = [o for o in objects if o.get("frontend_referenced") or o.get("backend_referenced")]

    results = {"ok": [], "missing": [], "drift": [], "unknown": []}
    for obj in objects:
        kind, name = obj["kind"], obj["name"]
        entry = {"kind": kind, "name": name, "defined_in": obj["defined_in"], "security_sensitive": obj["security_sensitive"], "classification": None}
        drift = None
        if kind in ("table", "view"):
            if "." in name and name.split(".", 1)[0].lower() != "public":
                exists = None
                entry["reason"] = "non-public schema is intentionally not exposed through PostgREST"
            else:
                exists = table_exists(base, name, key)
        elif kind == "function":
            exists, drift = rpc_status(base, name, key, obj.get("signatures"), read_only=args.read_only, read_only_authoritative=bool(service_key))
        elif kind == "bucket":
            if not service_key:
                exists = None
            else:
                code, body = request(f"{base}/storage/v1/bucket", key)
                if code == 0 or code in (401, 403):
                    exists = None
                elif code == 200:
                    try:
                        names = {b.get("name") or b.get("id") for b in json.loads(body)}
                        exists = name in names
                    except Exception:
                        exists = None
                else:
                    exists = None
        else:
            exists = None

        if exists is True:
            if drift:
                entry["classification"] = "SIGNATURE_DRIFT"
                entry["drift"] = drift
                results["drift"].append(entry)
            else:
                results["ok"].append(entry)
        elif exists is None:
            entry["classification"] = "UNREACHABLE"
            results["unknown"].append(entry)
        else:
            entry["classification"] = ("SECURITY_REPAIR_REQUIRED" if obj["security_sensitive"] else "AUTO_REPAIR_SAFE")
            results["missing"].append(entry)

    browser_refs = set(contract.get("frontend", {}).get("edge_functions", []))
    edge_results = []
    preflight_failed = []
    for fn in contract.get("edge_functions", []):
        deployed = edge_exists(base, fn, key)
        entry = {"name": fn, "deployed": deployed, "http": None, "browser_preflight": None}
        if deployed and fn in browser_refs:
            ok, http = browser_preflight_ok(base, fn, key)
            entry["browser_preflight"] = ok
            entry["http"] = http
            if ok is False:
                preflight_failed.append(fn)
        edge_results.append(entry)

    failed = len(results["missing"]) + len(results["drift"])
    report = {"target": base, "frontend_only": args.frontend_only, "summary": {"ok": len(results["ok"]), "missing": len(results["missing"]), "drift": len(results["drift"]), "unknown": len(results["unknown"]), "edge_functions_missing": [e["name"] for e in edge_results if not e["deployed"]], "edge_functions_preflight_failed": preflight_failed}, "missing": results["missing"], "drift": results["drift"], "unknown": results["unknown"], "edge_functions": edge_results}
    Path(args.json_out).parent.mkdir(parents=True, exist_ok=True)
    Path(args.json_out).write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")

    print("Avenize Production Contract")
    print("─" * 28)
    print(f"Objects checked : {len(objects)}")
    print(f"OK              : {len(results['ok'])}")
    print(f"Missing         : {len(results['missing'])}")
    print(f"Drift           : {len(results['drift'])}")
    print(f"Unknown         : {len(results['unknown'])}")
    for e in edge_results:
        print(f"  edge {e['name']:<28} {'DEPLOYED' if e['deployed'] else 'MISSING'}")
    if results["missing"]:
        print("\nMissing objects:")
        for m in results["missing"][:40]:
            print(f"  [{m['classification']}] {m['kind']} {m['name']} <- {m['defined_in']}")
    if results["drift"]:
        print("\nSignature drift (function exists under a different signature):")
        for d in results["drift"][:40]:
            print(f"  function {d['name']}")
            print(f"    manifest: {', '.join(d['drift']['manifest']) or '(none recorded)'}")
            print(f"    live    : {d['drift']['live_params'] or '(no parameters)'}")
    for e in edge_results:
        if e.get("browser_preflight") is False:
            print(f"  edge {e['name']:<28} BROWSER-UNREACHABLE (OPTIONS {e['http']}, no CORS preflight)")
    verdict_ok = failed == 0 and all(e["deployed"] for e in edge_results) and not preflight_failed
    if not verdict_ok:
        print("\\nRESULT: CONTRACT BROKEN")
        return 1
    if args.read_only and results["unknown"]:
        print(f"\\nRESULT: INCOMPLETE ({len(results['unknown'])} objects could not be confirmed using read-only credentials)")
        return 2
    print("\\nRESULT: CONTRACT HOLDS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
