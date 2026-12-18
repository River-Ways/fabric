#!/usr/bin/env bash
# Regression tests for the vendored Superpowers brainstorming scripts.
#
# Guards the zombie-termination defect: stop-server.sh used `kill -0` as its
# liveness test, which succeeds for a zombie. After SIGKILL the server is
# reparented to PID 1, which does not reap it in a container, so the script
# reported "failed" and skipped the session cleanup that lives in the success
# path. `is_alive` now consults /proc/<pid>/stat and treats Z/X as terminated.
#
# Usage: bash scripts/test_skill_scripts.sh
# Exit: 0 all passed, 1 at least one failure.

set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$ROOT/.agents/skills/brainstorming/scripts"
STOP="$SRC/stop-server.sh"
START="$SRC/start-server.sh"

pass=0
fail=0

status_of() { python3 -c 'import sys,json;print(json.load(sys.stdin).get("status",""))' 2>/dev/null; }

proc_state() {
  python3 - "$1" <<'PY' 2>/dev/null
import sys
try:
    d = open('/proc/%s/stat' % sys.argv[1]).read()
    print(d[d.rfind(')') + 2:].split()[0])
except Exception:
    pass
PY
}

ok()   { echo "  PASS  $1"; pass=$((pass + 1)); }
bad()  { echo "  FAIL  $1 (expected '$2', got '$3')"; fail=$((fail + 1)); }
check(){ if [ "$2" = "$3" ]; then ok "$1"; else bad "$1" "$3" "$2"; fi; }

start_server() {
  local out
  out="$(timeout 30 "$START" --background 2>&1)"
  SD="$(printf '%s' "$out" | python3 -c "import sys,json,re;m=re.search(r'\{.*\}',sys.stdin.read(),re.S);print(json.loads(m.group(0))['screen_dir'].rsplit('/content',1)[0])" 2>/dev/null)"
  PID="$(cat "$SD/state/server.pid" 2>/dev/null)"
}

mkdir_state() {
  mkdir -p "$1/state"
  echo "$2" > "$1/state/server.pid"
  printf '%032d' 0 > "$1/state/server-instance-id"
}

cleanup() {
  local pids
  pids="$(ps -eo pid,cmd 2>/dev/null | grep -E 'node server\.cjs --brainstorm-server-id' | grep -v grep | awk '{print $1}')"
  for p in $pids; do kill -9 "$p" 2>/dev/null; done
  rm -rf /tmp/brainstorm-* /tmp/bt-test-* 2>/dev/null
}
trap cleanup EXIT

echo "T1  normal termination (server alive at entry)"
if start_server; then
  check "T1a status is stopped" "$("$STOP" "$SD" | status_of)" "stopped"
  [ -d "$SD" ] && d=exists || d=removed
  check "T1b ephemeral session dir removed" "$d" "removed"
else
  bad "T1  server failed to start" "started" "failed"
fi

echo "T2  zombie at entry (server SIGKILLed before stop)"
if start_server; then
  kill -9 "$PID" 2>/dev/null
  sleep 0.4
  check "T2a process really is a zombie" "$(proc_state "$PID")" "Z"
  # The defect: kill -0 still reports this dead process as alive.
  check "T2b kill -0 misreports the zombie as alive" "$(kill -0 "$PID" 2>/dev/null && echo alive || echo dead)" "alive"
  check "T2c status is stopped, not stale_pid/failed" "$("$STOP" "$SD" | status_of)" "stopped"
  [ -d "$SD" ] && d=exists || d=removed
  check "T2d ephemeral session dir removed" "$d" "removed"
else
  bad "T2  server failed to start" "started" "failed"
fi

echo "T3  stale PID: live unrelated process must not be signalled"
SD3=/tmp/bt-test-stale-$$
mkdir_state "$SD3" 0
sleep 120 &
SP=$!
echo "$SP" > "$SD3/state/server.pid"
check "T3a status is stale_pid" "$("$STOP" "$SD3" | status_of)" "stale_pid"
check "T3b unrelated process not signalled" "$(kill -0 "$SP" 2>/dev/null && echo alive || echo dead)" "alive"
kill -9 "$SP" 2>/dev/null
rm -rf "$SD3"

echo "T4  bogus PID (process does not exist)"
SD4=/tmp/bt-test-bogus-$$
mkdir_state "$SD4" 999999
check "T4  status is stale_pid" "$("$STOP" "$SD4" | status_of)" "stale_pid"
rm -rf "$SD4"

echo "T5  PID 1 protection"
SD5=/tmp/bt-test-pid1-$$
mkdir_state "$SD5" 1
check "T5a refuses to signal PID 1" "$("$STOP" "$SD5" | status_of)" "stale_pid"
check "T5b PID 1 still alive" "$(kill -0 1 2>/dev/null && echo alive || echo dead)" "alive"
rm -rf "$SD5"

echo "T6  persistent (non-/tmp) session directory preserved"
SD6=/tmp/bt-test-persist-$
mkdir_state "$SD6" 999998
"$STOP" "$SD6" >/dev/null 2>&1
[ -d "$SD6" ] && d=kept || d=deleted
check "T6  persistent directory kept" "$d" "kept"
rm -rf "$SD6"

echo "T7  traversal alias must not delete a generated temp session"
if start_server; then
  kill -9 "$PID" 2>/dev/null
  sleep 0.4
  TRAVERSAL_SD="/tmp/../${SD#/tmp/}"
  check "T7a traversal alias still stops zombie" "$("$STOP" "$TRAVERSAL_SD" | status_of)" "stopped"
  [ -d "$SD" ] && d=kept || d=removed
  check "T7b traversal alias cannot remove session directory" "$d" "kept"
  rm -rf -- "$SD"
else
  bad "T7 server failed to start" "started" "failed"
fi

echo
echo "RESULT: $pass passed, $fail failed"
[ "$fail" -eq 0 ] || exit 1
