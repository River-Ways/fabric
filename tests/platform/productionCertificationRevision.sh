#!/usr/bin/env bash
# Deterministic test for the deployment-revision contract.
#
# The defect this guards: nothing tied the live host to a repository commit.
# `verify-cloudflare-production.mjs` asserted only that Workers Builds injects
# WORKERS_CI_COMMIT_SHA — which proves a build RAN, not which revision is being
# served. A stale deploy, a rolled-back deploy, or an un-deployed merge were all
# indistinguishable from a correct release.
#
# These assertions are deterministic: they drive the checker against a local
# stub over loopback, so the outcome does not depend on Cloudflare, on the live
# database, or on any external service.
#
# Run: bash tests/platform/productionCertificationRevision.sh
set -u

CHECKER="scripts/verify-deployment-revision.mjs"
PASS=0
FAIL=0
STUB_DIR="$(mktemp -d)"
# Ephemeral port, not a fixed one. A fixed port collides with a stub leaked by a
# previous run (including the teeth check), and the suite then reads the WRONG
# stub's file — it failed exactly that way once. Ask the OS for a free port.
STUB_PORT="$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1]); s.close()')"
STUB_PID=""

ok  () { PASS=$((PASS+1)); printf 'PASS  %s\n' "$1"; }
bad () { FAIL=$((FAIL+1)); printf 'FAIL  %s\n' "$1"; }

cleanup() {
  [ -n "$STUB_PID" ] && kill "$STUB_PID" 2>/dev/null
  rm -rf "$STUB_DIR"
}
trap cleanup EXIT

# A stub host serving exactly one file: build-revision.json (or nothing).
start_stub() {
  local body="$1"
  if [ "$body" = "__absent__" ]; then
    rm -f "$STUB_DIR/build-revision.json"
  else
    printf '%s' "$body" > "$STUB_DIR/build-revision.json"
  fi
}

# Run the checker against the stub. Prints "exit=<code>|MATCH line".
run_checker() {
  local out rc
  out=$(APP_URL="http://127.0.0.1:$STUB_PORT" node "$CHECKER" 2>&1); rc=$?
  printf 'exit=%s|%s' "$rc" "$(printf '%s' "$out" | grep -E '^MATCH:' | tail -1)"
}

# --- plumbing must exist (a deleted marker is a silent regression) ---
[ -f "$CHECKER" ] && ok "checker exists" || bad "checker is missing"
[ -f scripts/build-revision.mjs ] && ok "revision build step exists" || bad "build-revision.mjs is missing"

grep -q 'build-revision\.mjs' package.json \
  && ok "build pipeline bakes the revision" \
  || bad "build pipeline does not bake the revision"

grep -q 'verify-deployment-revision\.mjs' scripts/verify-production.sh \
  && ok "production gate consumes the revision check" \
  || bad "production gate does not consume the revision check"

# --- unreachable host must refuse, never pass ---
result=$(APP_URL="http://127.0.0.1:9" node "$CHECKER" >/dev/null 2>&1; echo "exit=$?")
[ "$result" = "exit=3" ] \
  && ok "unreachable host refuses with exit 3 (never a pass)" \
  || bad "unreachable host gave '$result', expected exit=3"

# --- drive the remaining paths against a real local stub ---
( cd "$STUB_DIR" && python3 -m http.server "$STUB_PORT" --bind 127.0.0.1 >/dev/null 2>&1 ) &
STUB_PID=$!

# Poll for readiness instead of a fixed sleep. A blind sleep is a race, and on a
# slow machine it yields a spurious failure that looks like a contract break.
stub_ready=0
for _ in $(seq 1 60); do
  code=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$STUB_PORT/" 2>/dev/null)
  [ -n "$code" ] && [ "$code" != "000" ] && { stub_ready=1; break; }
  sleep 0.1
done
if [ "$stub_ready" != "1" ]; then
  bad "the local stub host did not become ready — cannot exercise the contract"
  printf '\nassertions passed: %s | failed: %s\n' "$PASS" "$FAIL"
  echo "RESULT: DEPLOYMENT REVISION CONTRACT BROKEN"
  exit 1
fi

EXPECTED=$(git rev-parse HEAD)

start_stub "{\"commit\":\"deadbeefdeadbeefdeadbeefdeadbeefdeadbeef\"}"
result=$(run_checker)
case "$result" in
  exit=5\|*"MATCH: NO"*) ok "a different served revision fails with exit 5 (stale deploy detected)" ;;
  *) bad "mismatched revision gave '$result', expected exit=5 + MATCH: NO" ;;
esac

start_stub "__absent__"
result=$(run_checker)
case "$result" in
  exit=4\|*"MATCH: NO"*) ok "a host serving no marker fails with exit 4 (pre-marker deploy)" ;;
  *) bad "absent marker gave '$result', expected exit=4 + MATCH: NO" ;;
esac

start_stub "{\"commit\":\"$EXPECTED\"}"
result=$(run_checker)
case "$result" in
  exit=0\|*"MATCH: YES"*) ok "the expected revision passes with exit 0" ;;
  *) bad "matching revision gave '$result', expected exit=0 + MATCH: YES" ;;
esac

# --- an unknown expected commit must never be certified ---
grep -q "expected !== 'unknown'" "$CHECKER" \
  && ok "an unresolvable expected commit can never MATCH" \
  || bad "checker does not guard against an unknown expected commit"

printf '\nassertions passed: %s | failed: %s\n' "$PASS" "$FAIL"
[ "$FAIL" = "0" ] && { echo "RESULT: DEPLOYMENT REVISION CONTRACT HOLDS"; exit 0; }
echo "RESULT: DEPLOYMENT REVISION CONTRACT BROKEN"
exit 1
