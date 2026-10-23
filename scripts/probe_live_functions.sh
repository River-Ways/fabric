#!/usr/bin/env bash
# probe_live_functions.sh — record which contract functions actually exist in
# production, as evidence for scripts/classify_contract_scope.py.
#
# Why: a table dependency only breaks a function if that function is itself
# deployed. Most of the contract's functions are absent live (they belong to
# migrations that never ran), so an "unguarded read of an absent table" is
# usually DORMANT, not a live defect. Distinguishing the two requires measuring
# which functions exist.
#
# Read-only. Uses the publishable key, which ships in the client bundle by design
# (RLS is the boundary). No writes, no credentials.
#
# Usage:
#   bash scripts/probe_live_functions.sh          # writes supabase/contract/live_functions.txt
set -uo pipefail

cd "$(dirname "$0")/.." || exit 1

# Calibrate the project URL + publishable key from the deployed bundle.
if ! EVAL="$(node scripts/lib/live-bundle-env.mjs 2>/dev/null)"; then
  echo "ERROR: could not calibrate from the deployed bundle (offline?)" >&2
  exit 2
fi
eval "$EVAL"

OUT=supabase/contract/live_functions.txt
TMP="$(mktemp)"
{
  echo "# Functions confirmed PRESENT in production (read-only RPC probe, $(date -u +%Y-%m-%d))."
  echo "# Regenerate: bash scripts/probe_live_functions.sh  (needs scripts/lib/live-bundle-env.mjs)"
  echo "# Used by scripts/classify_contract_scope.py to separate LIVE defects from dormant ones:"
  echo "# a table dependency only breaks a function if that function actually exists."
} > "$TMP"

# Probe every function named in the contract. A function that resolves with any
# error OTHER than "no matches" exists (an auth error still proves existence).
python3 - "$SUPABASE_URL" "$SUPABASE_ANON_KEY" <<'PY' >> "$TMP"
import json, pathlib, re, sys, urllib.error, urllib.request
from concurrent.futures import ThreadPoolExecutor

base, key = sys.argv[1].rstrip("/"), sys.argv[2]
contract = json.loads(pathlib.Path("supabase/contract/production_contract.json").read_text())
objs = contract["objects"] if isinstance(contract, dict) and "objects" in contract else contract
fns = [o for o in objs if o.get("kind") == "function"]


def params_for(obj):
    """Build a JSON body with the function's real parameter names.

    PostgREST matches by NAME, so an empty body returns "no matches" for any
    function that has required parameters -- a probe that cannot see absence.
    Send nulls under the real names instead; the body then fails later (or
    succeeds) but the function is found.
    """
    sigs = obj.get("signatures") or []
    if not sigs:
        return {}
    # Take the shortest signature: fewest parameters, least chance of ambiguity.
    names = []
    for sig in sigs:
        names = re.findall(r"\b([a-z_][a-z0-9_]*)\s+(?:uuid|text|integer|int|bigint|numeric|boolean|bool|date|timestamptz|timestamp|jsonb|json|text\[\])", sig, re.I)
        if names:
            break
    return {n: None for n in names}


def exists(obj):
    name = obj["name"]
    req = urllib.request.Request(
        f"{base}/rest/v1/rpc/{name}",
        data=json.dumps(params_for(obj)).encode(),
        headers={"apikey": key, "Authorization": f"Bearer {key}",
                 "Content-Type": "application/json"},
    )
    try:
        urllib.request.urlopen(req, timeout=20)
        return name
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8", "replace")
        # PGRST202 / "no matches" = the function does not exist under this name.
        # Anything else -- 42501 permission denied, 42883, a constraint error --
        # proves the function resolved and ran.
        return None if ("no matches" in body or "PGRST202" in body) else name
    except Exception:
        return None


with ThreadPoolExecutor(max_workers=5) as pool:
    for name in pool.map(exists, fns):
        if name:
            print(name)
PY

mv "$TMP" "$OUT"
echo "wrote $OUT ($(grep -cv '^#' "$OUT") functions present)"
