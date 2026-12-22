#!/usr/bin/env bash
# Negative and positive controls for scripts/verify-production-artifact.sh
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SCRIPT="$ROOT/scripts/verify-production-artifact.sh"
pass=0; fail=0
ok(){ echo "  ok   $1"; pass=$((pass+1)); }
no(){ echo "  FAIL $1"; fail=$((fail+1)); }

free_port(){ python3 -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1]);s.close()'; }
serve(){ # $1=dir $2=port
  python3 -m http.server "$2" --bind 127.0.0.1 --directory "$1" >/dev/null 2>&1 &
  echo $!; }
wait_up(){ for _ in $(seq 1 40); do curl -fsS "http://127.0.0.1:$1/app/index.html" >/dev/null 2>&1 && return 0; sleep 0.15; done; return 1; }

mk(){ # $1=dir $2=js payload
  mkdir -p "$1/app" "$1/assets"
  echo '<html><script type="module" src="/assets/index.js"></script></html>' > "$1/app/index.html"
  printf '%s' "$2" > "$1/assets/index.js"; }

D=$(mktemp -d); mk "$D" 'var c={u:"https://placeholder.supabase.co",k:"placeholder-anon-key"};'
PORT=$(free_port); PID=$(serve "$D" "$PORT"); wait_up "$PORT" || echo "  (server did not start)"
out=$(bash "$SCRIPT" "http://127.0.0.1:$PORT" 2>&1); rc=$?
{ [ $rc -ne 0 ] && grep -q "placeholder.supabase.co" <<<"$out"; } && ok "NEGATIVE CONTROL: placeholder artifact fails" || no "placeholder artifact passed: $out"
kill "$PID" 2>/dev/null

D2=$(mktemp -d); mk "$D2" 'var c={u:"https://abcdefghijklmnopqrst.supabase.co",k:"sb_publishable_x"};'
PORT2=$(free_port); PID2=$(serve "$D2" "$PORT2"); wait_up "$PORT2" || echo "  (server did not start)"
out2=$(bash "$SCRIPT" "http://127.0.0.1:$PORT2" 2>&1); rc2=$?
{ [ $rc2 -eq 0 ] && grep -q "ARTIFACT OK" <<<"$out2"; } && ok "positive control: real configuration passes" || no "real configuration rejected: $out2"
kill "$PID2" 2>/dev/null

D3=$(mktemp -d); mk "$D3" 'var c={k:"placeholder-anon-key"};'
PORT3=$(free_port); PID3=$(serve "$D3" "$PORT3"); wait_up "$PORT3" || echo "  (server did not start)"
out3=$(bash "$SCRIPT" "http://127.0.0.1:$PORT3" 2>&1); rc3=$?
{ [ $rc3 -ne 0 ] && grep -q "no Supabase project host" <<<"$out3"; } && ok "rejects a build with no project host" || no "missing project host accepted: $out3"
kill "$PID3" 2>/dev/null

rm -rf "$D" "$D2" "$D3"
echo "artifact verifier: $pass passed, $fail failed"
exit $([ $fail -eq 0 ] && echo 0 || echo 1)
