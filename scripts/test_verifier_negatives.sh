#!/usr/bin/env bash
# test_verifier_negatives.sh — prove the production verifiers FAIL CLOSED.
#
# Simulates absent objects, a lying 404 body, and network failures without
# touching production: the verifiers are pointed at a throwaway local HTTP
# server. A probe that cannot be completed must never be reported as a pass.
#
# HERMETICITY: this suite must not be able to reach a live project. It sources
# scripts/lib/hermetic_env.sh, refuses to start if any Supabase environment name
# points at a non-loopback host, and scrubs every spelling for each invocation.
# See that file for why both halves are required.
#
# Usage: bash scripts/test_verifier_negatives.sh
set -u
cd "$(dirname "$0")/.."

# shellcheck source=scripts/lib/hermetic_env.sh
. scripts/lib/hermetic_env.sh

# Drop every Supabase name, then verify the drop held. `neutralize` handles the
# common case (a developer or CI job that exported the Vite build variables);
# `assert_hermetic` is the backstop that catches a spelling the list misses. A
# suite that silently probes production is worse than one that fails, because it
# looks green.
neutralize_supabase_env
if ! assert_hermetic; then
  echo "negative checks aborted: environment is not hermetic" >&2
  exit 1
fi

PASS=0; FAIL=0

# These verifiers read SUPABASE_URL *or* VITE_SUPABASE_URL
# (see verify_production_contract.py) and take the key from a fallback chain
# (SUPABASE_SERVICE_ROLE_KEY / SUPABASE_KEY / SUPABASE_ANON_KEY /
# VITE_SUPABASE_ANON_KEY). Clear the whole family first: each probe below sets
# only SUPABASE_URL for its child, so on a machine that has any of the others
# exported the "offline fixture" probes silently fell through to a LIVE host.
# Measured before this guard: the suite hung for 3m20s and failed the unit gate
# with a 180s timeout; with a clean environment it passes in under a second.
# CI has these unset, which is why the gate was green there while being
# environment-dependent for everyone else.
unset SUPABASE_URL VITE_SUPABASE_URL SUPABASE_KEY SUPABASE_ANON_KEY \
      VITE_SUPABASE_ANON_KEY SUPABASE_SERVICE_ROLE_KEY 2>/dev/null || true
ok()  { PASS=$((PASS+1)); printf 'ok    %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf 'FAIL  %s\n' "$1"; }

# --- verify_live_db.sh: unreachable host must be inconclusive, not ok --------
#
# Every invocation below must scrub the VITE_-prefixed names as well as the
# plain ones. `verify-production.sh` and `verify_production_contract.py` resolve
# their target as SUPABASE_URL *or* VITE_SUPABASE_URL, and a workstation or CI
# job that exported the Vite build variables therefore kept pointing at the REAL
# project: `env -u SUPABASE_URL` alone silently left the suite probing production
# instead of the local fixture. That made the suite non-hermetic (it contacted a
# live database despite the header claiming otherwise) and slow — 535 contract
# objects over a real network took ~9 minutes, past the harness's own timeout, so
# the failure looked like a hang. `$SCRUB` (from hermetic_env.sh) neutralizes
# every spelling.

out=$("${SCRUB[@]}" SUPABASE_URL="http://127.0.0.1:59999" SUPABASE_ANON_KEY="dummy" \
      PROBE_MAX_TIME=2 bash scripts/verify_live_db.sh 2>&1); rc=$?
[ "$rc" -ne 0 ] && ok "unreachable host -> nonzero (exit $rc)" || bad "unreachable host returned 0"
printf '%s' "$out" | grep -q "???.*unreachable" && ok "unreachable labeled inconclusive" || bad "unreachable not labeled"
printf '%s' "$out" | grep -qE "^ok.*unreachable" && bad "unreachable reported as ok" || ok "no 'ok' for unreachable host"

# --- verify_live_db.sh: missing key must exit 2 -----------------------------
out=$("${SCRUB[@]}" SUPABASE_URL="http://127.0.0.1:59999" \
      bash scripts/verify_live_db.sh 2>&1); rc=$?
[ "$rc" = "2" ] && ok "missing key -> exit 2" || bad "missing key exit was $rc"

# --- a server that lies (every response says PGRST205) must FAIL ------------
LIESRV=$(mktemp -d)
cat > "$LIESRV/server.py" <<'PY'
import http.server, socketserver
class H(http.server.BaseHTTPRequestHandler):
    def _r(self):
        body = b'{"code":"PGRST205","message":"Could not find the table in the schema cache"}'
        self.send_response(404); self.send_header('Content-Type','application/json')
        self.send_header('Content-Length', str(len(body))); self.end_headers(); self.wfile.write(body)
    do_GET = do_POST = _r
    def log_message(self, *a): pass
with socketserver.TCPServer(("127.0.0.1", 0), H) as s:
    print(s.server_address[1], flush=True)
    s.serve_forever()
PY
python3 "$LIESRV/server.py" > "$LIESRV/port" 2>&1 &
SRV=$!
cleanup() { kill "$SRV" 2>/dev/null; wait "$SRV" 2>/dev/null; rm -rf "$LIESRV"; }
trap cleanup EXIT
for _ in $(seq 1 60); do [ -s "$LIESRV/port" ] && break; sleep 0.1; done
PORT=$(head -1 "$LIESRV/port" 2>/dev/null | tr -dc '0-9')
if [ -z "$PORT" ]; then
  bad "fixture server failed to start"
else
  out=$("${SCRUB[@]}" SUPABASE_URL="http://127.0.0.1:$PORT" SUPABASE_ANON_KEY="dummy" \
        PROBE_MAX_TIME=3 bash scripts/verify_live_db.sh 2>&1); rc=$?
  [ "$rc" -ne 0 ] && ok "lying 404 server -> nonzero (exit $rc)" || bad "lying 404 server passed"
  printf '%s' "$out" | grep -q "FAIL" && ok "PGRST205 reported as FAIL" || bad "PGRST205 not reported"

  out=$("${SCRUB[@]}" APP_URL="http://127.0.0.1:$PORT" bash scripts/verify-production.sh 2>&1); rc=$?
  [ "$rc" -ne 0 ] && ok "non-SPA app host -> nonzero (exit $rc)" || bad "non-SPA host returned 0"

  out=$("${SCRUB[@]}" APP_URL="http://127.0.0.1:$PORT" bash scripts/verify-production.sh --allow-unconfirmed 2>&1); rc=$?
  [ "$rc" -ne 0 ] && ok "--allow-unconfirmed still fails real failures (exit $rc)" || bad "--allow-unconfirmed masked a real failure"
fi

echo
echo "negative checks passed: $PASS | failed: $FAIL"
[ "$FAIL" -eq 0 ] || exit 1
