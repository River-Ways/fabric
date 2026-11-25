#!/usr/bin/env bash
# test_verifier_negatives.sh — prove the production verifiers FAIL CLOSED.
#
# Simulates absent objects, a lying 404 body, and network failures without
# touching production: the verifiers are pointed at a throwaway local HTTP
# server. A probe that cannot be completed must never be reported as a pass.
#
# Usage: bash scripts/test_verifier_negatives.sh
set -u
cd "$(dirname "$0")/.."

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
out=$(SUPABASE_URL="http://127.0.0.1:59999" SUPABASE_ANON_KEY="dummy" \
      PROBE_MAX_TIME=2 bash scripts/verify_live_db.sh 2>&1); rc=$?
[ "$rc" -ne 0 ] && ok "unreachable host -> nonzero (exit $rc)" || bad "unreachable host returned 0"
printf '%s' "$out" | grep -q "???.*unreachable" && ok "unreachable labeled inconclusive" || bad "unreachable not labeled"
printf '%s' "$out" | grep -qE "^ok.*unreachable" && bad "unreachable reported as ok" || ok "no 'ok' for unreachable host"

# --- verify_live_db.sh: missing key must exit 2 -----------------------------
out=$(env -u SUPABASE_ANON_KEY -u SUPABASE_KEY SUPABASE_URL="http://127.0.0.1:59999" \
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
  out=$(SUPABASE_URL="http://127.0.0.1:$PORT" SUPABASE_ANON_KEY="dummy" \
        PROBE_MAX_TIME=3 bash scripts/verify_live_db.sh 2>&1); rc=$?
  [ "$rc" -ne 0 ] && ok "lying 404 server -> nonzero (exit $rc)" || bad "lying 404 server passed"
  printf '%s' "$out" | grep -q "FAIL" && ok "PGRST205 reported as FAIL" || bad "PGRST205 not reported"

  out=$(APP_URL="http://127.0.0.1:$PORT" bash scripts/verify-production.sh 2>&1); rc=$?
  [ "$rc" -ne 0 ] && ok "non-SPA app host -> nonzero (exit $rc)" || bad "non-SPA host returned 0"

  out=$(APP_URL="http://127.0.0.1:$PORT" bash scripts/verify-production.sh --allow-unconfirmed 2>&1); rc=$?
  [ "$rc" -ne 0 ] && ok "--allow-unconfirmed still fails real failures (exit $rc)" || bad "--allow-unconfirmed masked a real failure"
fi

echo
echo "negative checks passed: $PASS | failed: $FAIL"
[ "$FAIL" -eq 0 ] || exit 1
