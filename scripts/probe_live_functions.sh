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


def identity_args(sig: str) -> str:
    """Normalise a signature to "name type, name type" for comparison."""
    names = re.findall(
        r"\b([a-z_][a-z0-9_]*)\s+(uuid|text|integer|int|bigint|numeric|boolean|bool|"
        r"date|timestamptz|timestamp|jsonb|json|text\[\])", sig, re.I)
    return ", ".join(f"{n} {t.lower()}" for n, t in names)


def probe_sig(name, sig):
    """Probe ONE overload. Returns its identity-args string, or None if absent.

    PostgREST resolves a function by the NAMES of the supplied arguments, so an
    empty body matches only a zero-arg function. Sending each signature's own
    parameter names is what makes this overload-specific: `get_org_chart()` and
    `get_org_chart(p_business_id uuid)` must be probed separately, or a
    name-only verdict hides the fact that only one of them is deployed.
    """
    args = identity_args(sig) if sig else ""
    body = {n: None for n in re.findall(r"\b([a-z_][a-z0-9_]*)\s+", args)}
    req = urllib.request.Request(
        f"{base}/rest/v1/rpc/{name}",
        data=json.dumps(body).encode(),
        headers={"apikey": key, "Authorization": f"Bearer {key}",
                 "Content-Type": "application/json"},
    )
    try:
        urllib.request.urlopen(req, timeout=20)
        return args
    except urllib.error.HTTPError as e:
        raw = e.read().decode("utf-8", "replace")
        # PGRST202 / "no matches" = this signature is not deployed. Anything
        # else -- 42501 permission denied, 42883, a constraint error -- proves
        # the overload resolved and ran.
        if "no matches" in raw or "PGRST202" in raw:
            return None
        return args
    except Exception:
        return None


def exists(obj):
    """Probe EVERY overload; emit `name(args)` lines so liveness is per-signature.

    A bare `name` line is emitted only when the contract records no signature at
    all (so the classifier can stay permissive for it).
    """
    name = obj["name"]
    sigs = obj.get("signatures") or [""]
    found = []
    for sig in sigs:
        got = probe_sig(name, sig)
        if got is not None:
            found.append(got)
    return (name, sorted(set(found)), bool(sigs and any(sigs)))


with ThreadPoolExecutor(max_workers=5) as pool:
    for name, sigs_found, had_sigs in pool.map(exists, fns):
        if not sigs_found:
            continue
        for a in sigs_found:
            # Pin the signature when we have one; the classifier uses it to tell
            # `get_org_chart()` from `get_org_chart(p_business_id uuid)`.
            print(f"{name}({a})" if (a or had_sigs) else name)
PY

mv "$TMP" "$OUT"
echo "wrote $OUT ($(grep -cv '^#' "$OUT") functions present)"
