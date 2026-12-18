#!/usr/bin/env bash
# Stop the brainstorm server and clean up
# Usage: stop-server.sh <session_dir>
#
# Kills the server process. Only deletes session directory if it's
# under /tmp (ephemeral). Persistent directories (.superpowers/) are
# kept so mockups can be reviewed later.

SESSION_DIR="$1"

if [[ -z "$SESSION_DIR" ]]; then
  echo '{"error": "Usage: stop-server.sh <session_dir>"}'
  exit 1
fi

STATE_DIR="${SESSION_DIR}/state"
PID_FILE="${STATE_DIR}/server.pid"
SERVER_ID_FILE="${STATE_DIR}/server-instance-id"

mark_stopped() {
  local reason="$1"
  rm -f "${STATE_DIR}/server-info"
  printf '{"reason":"%s","timestamp":%s}\n' "$reason" "$(date +%s)" > "${STATE_DIR}/server-stopped"
}

# Report a PID's kernel process state, e.g. S (sleeping), Z (zombie).
# /proc/<pid>/stat is "pid (comm) state ..."; comm may contain spaces and
# parentheses, so parse from the last ')'.
process_state() {
  local pid="$1" stat
  [[ -r "/proc/$pid/stat" ]] || return 1
  stat="$(cat "/proc/$pid/stat" 2>/dev/null)" || return 1
  stat="${stat##*) }"
  printf '%s\n' "${stat%% *}"
}

# True only while the process is alive AND not a zombie. A killed process that
# has not been reaped by its parent still answers kill -0, so kill -0 alone
# reports a dead server as running.
is_alive() {
  local pid="$1" st
  kill -0 "$pid" 2>/dev/null || return 1
  st="$(process_state "$pid")" || return 0
  [[ "$st" == Z || "$st" == X ]] && return 1
  return 0
}

# Ephemeral session directories are removed; persistent ones are kept so
# mockups can be reviewed later.
cleanup_session_dir() {
  local session_name tmp_root parent_root

  # Only remove the exact ephemeral directory shape created by start-server.sh:
  # /tmp/brainstorm-<script-pid>-<epoch>. A lexical /tmp/ prefix alone is not
  # sufficient: /tmp/../../somewhere would otherwise escape the temp directory.
  session_name="${SESSION_DIR##*/}"
  [[ "$session_name" =~ ^brainstorm-[0-9]+-[0-9]+$ ]] || return 0
  [[ "$(dirname -- "$SESSION_DIR")" == "/tmp" ]] || return 0
  [[ ! -L "$SESSION_DIR" ]] || return 0

  tmp_root="$(cd -P -- /tmp 2>/dev/null && pwd -P)" || return 0
  parent_root="$(cd -P -- "$(dirname -- "$SESSION_DIR")" 2>/dev/null && pwd -P)" || return 0
  [[ "$parent_root" == "$tmp_root" ]] || return 0

  rm -rf -- "$SESSION_DIR"
  return 0
}

read_expected_server_id() {
  [[ -f "$SERVER_ID_FILE" ]] || return 1
  local id
  id="$(tr -d '\r\n' < "$SERVER_ID_FILE" 2>/dev/null || true)"
  [[ "$id" =~ ^[A-Za-z0-9_-]{32,64}$ ]] || return 1
  printf '%s\n' "$id"
}

command_line_for_pid() {
  local pid="$1"
  if [[ -r "/proc/$pid/cmdline" ]]; then
    tr '\0' '\n' < "/proc/$pid/cmdline" 2>/dev/null || true
    return 0
  fi
  ps -ww -p "$pid" -o command= 2>/dev/null || ps -f -p "$pid" 2>/dev/null | sed '1d' || true
}

command_has_server_id() {
  local pid="$1"
  local expected="$2"
  local expected_arg="--brainstorm-server-id=$expected"
  if [[ -r "/proc/$pid/cmdline" ]]; then
    local arg
    while IFS= read -r -d '' arg || [[ -n "$arg" ]]; do
      [[ "$arg" == "$expected_arg" ]] && return 0
    done < "/proc/$pid/cmdline"
    return 1
  fi
  local command_line
  command_line="$(command_line_for_pid "$pid")"
  [[ -n "$command_line" ]] || return 1
  case " $command_line " in
    *" $expected_arg "*) return 0 ;;
    *) return 1 ;;
  esac
}

# Confirm a PID has this session's per-start instance id, not just a familiar
# process name. Ambiguous or legacy metadata fails closed as stale_pid.
is_brainstorm_server() {
  is_alive "$1" || return 1
  local expected_id
  expected_id="$(read_expected_server_id)" || return 1
  command_has_server_id "$1" "$expected_id" || return 1
  return 0
}

if [[ -f "$PID_FILE" ]]; then
  pid=$(cat "$PID_FILE")

  # Refuse to signal a PID we can't prove is our server. A stale pid file may
  # point at an unrelated process after a reboot/PID wraparound.
  if ! is_brainstorm_server "$pid"; then
    rm -f "$PID_FILE" "$SERVER_ID_FILE"
    if [[ "$(process_state "$pid")" == Z ]]; then
      mark_stopped "zombie"
      cleanup_session_dir
      echo '{"status": "stopped"}'
      exit 0
    fi
    mark_stopped "stale_pid"
    echo '{"status": "stale_pid"}'
    exit 0
  fi

  # Try to stop gracefully, fallback to force if still alive
  kill "$pid" 2>/dev/null || true

  # Wait for graceful shutdown (up to ~2s)
  for _ in {1..20}; do
    if ! is_alive "$pid"; then
      break
    fi
    sleep 0.1
  done

  # If still running, escalate to SIGKILL
  if is_alive "$pid"; then
    kill -9 "$pid" 2>/dev/null || true

    # Give SIGKILL a moment to take effect
    sleep 0.1
  fi

  if is_alive "$pid"; then
    echo '{"status": "failed", "error": "process still running"}'
    exit 1
  fi

  rm -f "$PID_FILE" "$SERVER_ID_FILE" "${STATE_DIR}/server.log"
  mark_stopped "stop-server.sh"

  cleanup_session_dir

  echo '{"status": "stopped"}'
else
  echo '{"status": "not_running"}'
fi
