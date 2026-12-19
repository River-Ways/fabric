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

# --- calibration attribution: a red gate must name the real cause -------------
# Production ships the Supabase target inside the frontend bundle. When that
# bundle carries no usable target, the sentinel must say so instead of telling
# the operator to set an environment variable.
FIXTURE=$(mktemp -d)
printf 'placeholder' > "$FIXTURE/mode"
printf 'const u="https://placeholder.supabase.co";const k="";' > "$FIXTURE/placeholder.js"
printf 'console.log("bundle with no supabase target");' > "$FIXTURE/noconfig.js"
printf 'const u="https://zzzznotarealproject.supabase.co";const k="sb_publishable_fixture123";' > "$FIXTURE/configured.js"
cat > "$FIXTURE/server.py" <<'PY'
import http.server, os, socketserver
ROOT = os.environ["FIXTURE_ROOT"]
INDEX = '<html><head><script type="module" src="/assets/index-TEST.js"></script></head></html>'
class H(http.server.BaseHTTPRequestHandler):
    def _send(self, code, body, ctype="text/html"):
        b = body.encode()
        self.send_response(code); self.send_header('Content-Type', ctype)
        self.send_header('Content-Length', str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        mode = open(os.path.join(ROOT, "mode")).read().strip()
        p = self.path.split("?")[0]
        if p.endswith("/assets/index-TEST.js"):
            if mode == "nobundle":
                return self._send(404, "not found")
            with open(os.path.join(ROOT, mode + ".js")) as f:
                return self._send(200, f.read(), "application/javascript")
        if p.endswith("/") or p.endswith("/app"):
            return self._send(200, "<html><body>no bundle here</body></html>" if mode == "nobundle" else INDEX)
        return self._send(404, "not found")
    def log_message(self, *a): pass
with socketserver.TCPServer(("127.0.0.1", 0), H) as s:
    print(s.server_address[1], flush=True)
    s.serve_forever()
PY
FIXTURE_ROOT="$FIXTURE" python3 "$FIXTURE/server.py" > "$FIXTURE/port" 2>&1 &
FIX=$!
fixture_cleanup() { kill "$FIX" 2>/dev/null; wait "$FIX" 2>/dev/null; rm -rf "$FIXTURE"; }
trap 'fixture_cleanup; cleanup' EXIT
for _ in $(seq 1 60); do [ -s "$FIXTURE/port" ] && break; sleep 0.1; done
FPORT=$(head -1 "$FIXTURE/port" 2>/dev/null | tr -dc '0-9')
set_mode() { printf '%s' "$1" > "$FIXTURE/mode"; }

if [ -z "$FPORT" ]; then
  bad "bundle fixture server failed to start"
else
  set_mode placeholder
  out=$(APP_URL="http://127.0.0.1:$FPORT/app" bash scripts/verify-production.sh 2>&1); rc=$?
  [ "$rc" = "2" ] && ok "placeholder bundle -> verify-production exit 2" || bad "placeholder bundle exit was $rc"
  printf '%s' "$out" | grep -q "CALIBRATION:" && ok "placeholder bundle failure is attributed" || bad "placeholder bundle failure not attributed"
  printf '%s' "$out" | grep -q "placeholder\.supabase\.co" && ok "placeholder host named in the verdict" || bad "placeholder host not named"

  set_mode noconfig
  out=$(APP_URL="http://127.0.0.1:$FPORT/app" bash scripts/verify-production.sh 2>&1); rc=$?
  [ "$rc" = "2" ] && ok "unconfigured bundle -> verify-production exit 2" || bad "unconfigured bundle exit was $rc"
  printf '%s' "$out" | grep -q "carries no Supabase URL/publishable key" && ok "unconfigured bundle named" || bad "unconfigured bundle not named"

  set_mode nobundle
  out=$(APP_URL="http://127.0.0.1:$FPORT/app" bash scripts/verify-production.sh 2>&1); rc=$?
  [ "$rc" = "2" ] && ok "host without a bundle -> verify-production exit 2" || bad "no-bundle exit was $rc"
  printf '%s' "$out" | grep -qF "served no /assets/*.js bundle" && ok "missing bundle named" || bad "missing bundle not named"

  set_mode placeholder
  out=$(APP_URL="http://127.0.0.1:$FPORT/app" bash scripts/e2e-production.sh 2>&1); rc=$?
  [ "$rc" = "1" ] && ok "placeholder bundle -> e2e-production exit 1" || bad "e2e placeholder exit was $rc"
  printf '%s' "$out" | grep -q "placeholder\.supabase\.co" && ok "e2e verdict names the placeholder host" || bad "e2e verdict did not name the cause"

  # Positive control: a configured bundle must still calibrate. The probes that
  # follow cannot reach the fixture host, so only the calibration line is asserted.
  set_mode configured
  out=$(timeout 60 env APP_URL="http://127.0.0.1:$FPORT/app" bash scripts/verify-production.sh 2>&1); rc=$?
  printf '%s' "$out" | grep -q "self-calibrated Supabase URL+publishable key" && ok "configured bundle still self-calibrates" || bad "configured bundle did not calibrate"
fi

echo
echo "negative checks passed: $PASS | failed: $FAIL"
[ "$FAIL" -eq 0 ] || exit 1
