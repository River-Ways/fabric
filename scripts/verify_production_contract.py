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
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONTRACT_PATH = ROOT / "supabase" / "contract" / "production_contract.json"
_OPENAPI_CACHE = None


def request(url, key, method="GET", body=None, timeout=20):
    headers = {"apikey": key, "Accept": "application/json"}
    if body is not None:
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(url, headers=headers, method=method, data=body)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as res:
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


def rpc_status(base, name, key, signatures):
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
        # A non-schema error means PostgREST resolved the function and began
        # processing it -- but ONLY when the request was actually processed.
        # An access failure is not resolution evidence: a rejected API key or a
        # denied grant returns 401/403 for ANY name, including one that does not
        # exist, so reading those as "exists" certifies nonexistent objects.
        # Business/RLS rejection (400/409/422) genuinely means the function was
        # found and executed, so that still counts as present.
        if '"pgrst202"' not in lower and not ("no matches" in lower and "schema cache" in lower):
            if code in (401, 403) or code >= 500:
                return None, None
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
    """Presence of a table, from the HTTP surface only.

    Returns True / False / None (UNKNOWN). The distinction is load-bearing: an
    ACCESS failure must never be read as evidence of existence.

      code 0      transport failure                 -> UNKNOWN
      404         PostgREST did not resolve it      -> False
      401 / 403   the request was DENIED            -> UNKNOWN
      5xx         server fault, not a resolution    -> UNKNOWN
      400 / 409   PostgREST resolved the relation
                  and rejected the request itself   -> True

    The previous implementation returned True for everything that was not 404,
    so a denied request (401) certified a table that may not exist. That is the
    false pass this function now refuses to make. A caller that needs a
    definitive answer must consult the catalog, not this probe.
    """
    code, _ = request(f"{base}/rest/v1/{name}?limit=0", key, "HEAD")
    if code == 0:
        return None
    if code == 404:
        return False
    if code in (401, 403) or code >= 500:
        return None
    return True


def _sql_literal(s: str) -> str:
    """Quote a string for a SQL literal. Doubling the quote is the SQL-standard
    escape and is what PostgreSQL expects; this is defence in depth, since the
    names come from the committed contract manifest rather than user input."""
    return "'" + str(s).replace("'", "''") + "'"


def catalog_lookup(names_by_kind: dict) -> dict:
    """Resolve object presence from pg_catalog. Independent evidence.

    Returns {name: (verdict, detail)} where verdict is "PRESENT", "ABSENT", or
    "UNAVAILABLE" when the catalog could not be consulted at all.

    Why this exists: the HTTP probe cannot distinguish "the object is absent"
    from "I was not allowed to ask". pg_catalog can, because it is queried
    directly rather than through the PostgREST authorization layer. This is a
    SEPARATE assurance result -- it does not overwrite the HTTP verdict, it
    resolves what the HTTP verdict left UNKNOWN.

    Deliberately requires SUPABASE_DB_URL and a working psql. When either is
    missing it returns UNAVAILABLE for everything, which stays UNKNOWN. It never
    guesses, and it never writes.
    """
    db_url = os.environ.get("SUPABASE_DB_URL")
    if not db_url:
        return {}
    try:
        import shutil
        import subprocess
        if not shutil.which("psql"):
            return {}
    except Exception:
        return {}

    tables = [n for n in names_by_kind.get("table", [])]
    views = [n for n in names_by_kind.get("view", [])]
    funcs = [n for n in names_by_kind.get("function", [])]
    buckets = [n for n in names_by_kind.get("bucket", [])]

    def arr(items):
        return "ARRAY[" + ",".join(_sql_literal(i) for i in items) + "]::text[]"

    parts = []
    if tables or views:
        rel = (tables or []) + (views or [])
        parts.append(
            f"select 'rel'||':'||relname from pg_class c "
            f"join pg_namespace n on n.oid=c.relnamespace "
            f"where n.nspname='public' and c.relname = any({arr(rel)})"
        )
    if funcs:
        parts.append(
            f"select 'fn'||':'||p.proname from pg_proc p "
            f"join pg_namespace n on n.oid=p.pronamespace "
            f"where n.nspname='public' and p.proname = any({arr(funcs)})"
        )
    if buckets:
        parts.append(
            f"select 'bk'||':'||id from storage.buckets where id = any({arr(buckets)})"
        )
    if not parts:
        return {}

    sql = " union all ".join(parts)
    try:
        proc = subprocess.run(
            ["psql", db_url, "-tAq", "-v", "ON_ERROR_STOP=1", "-c", sql],
            capture_output=True, text=True, timeout=120,
        )
    except Exception:
        return {}
    if proc.returncode != 0:
        return {}

    found = set(line.strip() for line in proc.stdout.splitlines() if line.strip())
    out = {}
    for kind, names in (("rel", (tables or []) + (views or [])),
                        ("fn", funcs), ("bk", buckets)):
        for n in names:
            out[n] = ("PRESENT" if f"{kind}:{n}" in found else "ABSENT", "pg_catalog")
    return out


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
    })
    try:
        with urllib.request.urlopen(req, timeout=20) as res:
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

    # Independent evidence layer. The HTTP probe above cannot tell "absent" from
    # "not allowed to ask", so it leaves access-denied objects UNKNOWN. The
    # catalog can answer definitively, and it is consulted as a SEPARATE result
    # that resolves UNKNOWN -- it never overrides an HTTP verdict.
    names_by_kind = {}
    for obj in objects:
        names_by_kind.setdefault(obj["kind"], []).append(obj["name"])
    catalog = catalog_lookup(names_by_kind)
    catalog_used = bool(catalog)

    for obj in objects:
        kind, name = obj["kind"], obj["name"]
        entry = {"kind": kind, "name": name, "defined_in": obj["defined_in"], "security_sensitive": obj["security_sensitive"], "classification": None, "evidence": "http"}
        drift = None
        if kind in ("table", "view"):
            exists = table_exists(base, name, key)
        elif kind == "function":
            exists, drift = rpc_status(base, name, key, obj.get("signatures"))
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

        if exists is None and catalog_used and name in catalog:
            cverdict, cdetail = catalog[name]
            entry["catalog"] = cverdict
            entry["evidence"] = "pg_catalog"
            if cverdict == "PRESENT":
                # The HTTP layer could not reach a verdict (denied, or no
                # service key); the catalog says the object is there.
                exists = True
            elif cverdict == "ABSENT":
                exists = False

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
    print(f"\nRESULT: {'CONTRACT HOLDS' if verdict_ok else 'CONTRACT BROKEN'}")
    return 0 if verdict_ok else 1


if __name__ == "__main__":
    sys.exit(main())
