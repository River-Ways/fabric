#!/usr/bin/env bash
# Guards for the supabase/constitution manifest freshness gate (issue #864).
#
# Builds disposable fixtures under a temporary root: no database, no network,
# no credentials. Each case must fail for the stated reason, so a future
# refactor cannot turn the gate into a check that always passes.
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PASS=0
FAIL=0

ok()  { PASS=$((PASS + 1)); printf 'ok   %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fixture() {  # fixture <name> -> prints the fixture root
  local dir="$TMP/$1"
  mkdir -p "$dir/supabase/constitution" "$dir/scripts"
  cp -R "$ROOT/supabase/migrations" "$dir/supabase/migrations"
  cp -R "$ROOT/supabase/contract" "$dir/supabase/contract"
  cp -R "$ROOT/supabase/functions" "$dir/supabase/functions"
  cp "$ROOT/scripts/generate_supabase_manifests.py" "$dir/scripts/"
  cp "$ROOT/scripts/check_supabase_manifest_freshness.py" "$dir/scripts/"
  printf '%s' "$dir"
}

generate() {  # generate <fixture root>
  python3 "$1/scripts/generate_supabase_manifests.py" --root "$1" >/dev/null
}

freshness() {  # freshness <fixture root>; prints output, returns the CLI exit code
  python3 "$1/scripts/check_supabase_manifest_freshness.py" --root "$1" 2>&1
}

governance_check() {  # governance_check <fixture root>; prints "<status> <detail>", returns 0 on PASS
  python3 - "$1" "$ROOT" <<'PY'
import sys
from pathlib import Path

fixture = Path(sys.argv[1]).resolve()
repo = Path(sys.argv[2]).resolve()
sys.path.insert(0, str(repo / "scripts" / "governance"))
import checks  # noqa: E402

checks.ROOT = fixture
result = checks.check_supabase_manifests()
print(result.status, result.detail)
sys.exit(0 if result.status == "PASS" else 1)
PY
}

# 1. Freshly generated manifests are accepted.
dir="$(fixture fresh)"
generate "$dir"
if out="$(freshness "$dir")"; then ok "fresh manifests pass the freshness check"; else bad "fresh manifests pass the freshness check: $out"; fi
if out="$(governance_check "$dir")"; then ok "governance supabase.manifests passes on fresh manifests"; else bad "governance supabase.manifests passes on fresh manifests: $out"; fi

# 2. A hand-edited manifest is rejected and named.
python3 - "$dir" <<'PY'
import json, sys
from pathlib import Path

path = Path(sys.argv[1]) / "supabase" / "constitution" / "index-manifest.json"
data = json.loads(path.read_text(encoding="utf-8"))
data["counts"]["indexes"] = data["counts"]["indexes"] + 1
path.write_text(json.dumps(data, indent=2, sort_keys=True) + "\n", encoding="utf-8")
PY
code=0; out="$(freshness "$dir")" || code=$?
if [ "$code" -ne 0 ] && printf '%s' "$out" | grep -q 'index-manifest.json'; then
  ok "a hand-edited manifest fails and is named"
else
  bad "a hand-edited manifest fails and is named (exit $code): $out"
fi
if out="$(governance_check "$dir")"; then bad "governance reports FAIL for a hand-edited manifest: $out"; else ok "governance reports FAIL for a hand-edited manifest"; fi

# 3. A new migration that changes policy output but was never regenerated fails.
dir="$(fixture stale-migration)"
generate "$dir"
printf 'create policy fixture_manifest_policy on public.fixture_table;\n' \
  >"$dir/supabase/migrations/20990101000000_fixture_policy.sql"
code=0; out="$(freshness "$dir")" || code=$?
if [ "$code" -ne 0 ] && printf '%s' "$out" | grep -q 'policy-manifest.json'; then
  ok "an unregenerated migration fails and names policy-manifest.json"
else
  bad "an unregenerated migration fails and names policy-manifest.json (exit $code): $out"
fi

# 4. A new edge function that was never regenerated fails.
dir="$(fixture stale-edge-function)"
generate "$dir"
mkdir -p "$dir/supabase/functions/fixture-function"
printf 'export default () => new Response("ok")\n' >"$dir/supabase/functions/fixture-function/index.ts"
code=0; out="$(freshness "$dir")" || code=$?
if [ "$code" -ne 0 ] && printf '%s' "$out" | grep -q 'edge-function-manifest.json'; then
  ok "an unregenerated edge function fails and names edge-function-manifest.json"
else
  bad "an unregenerated edge function fails and names edge-function-manifest.json (exit $code): $out"
fi

# 5. A missing manifest still fails (the pre-existing shape check is intact).
dir="$(fixture missing)"
generate "$dir"
rm "$dir/supabase/constitution/rpc-manifest.json"
if out="$(governance_check "$dir")"; then bad "a missing manifest still fails: $out"; else ok "a missing manifest still fails"; fi

printf 'passed: %d  failed: %d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
