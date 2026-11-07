#!/usr/bin/env bash
# apply_convergence_plan.sh — apply ONLY the reviewed, bounded convergence set
# to the LIVE Supabase database.
#
# Replaces the blind full-chain replay in apply_migrations_live.sh for this
# change. It applies exactly the migrations approved in
# `supabase/contract/convergence_plan.approved.json`, in order, and stops on the
# first failure.
#
# The reviewed set is obtained via `validate_convergence_plan.py`, which is
# FAIL-CLOSED: a plan that cannot be parsed, is missing/malformed, differs from
# the approved snapshot, contains duplicates, names a file that is absent, or
# has a changed sha256 all exit NONZERO. An empty set is accepted ONLY when
# `--verify-live` independently proves the database is already converged.
# (The previous version read the plan with process substitution, so a JSON parse
# failure produced an empty set and reported "Nothing to apply" — a false
# convergence success. That path no longer exists.)
#
# Safety properties:
#   1. Validation failure or drift since review -> nonzero, nothing applied.
#   2. Refuses to apply without SUPABASE_DB_URL.
#   3. Refuses to apply without BACKUP_CONFIRMED=yes. This is an ACKNOWLEDGEMENT
#      from the operator, NOT proof a backup exists — take and verify the backup.
#   4. --dry-run validates and lists the set, touches nothing.
#   5. ON_ERROR_STOP=1 per file; halts on the first failure.
#   6. Credentials/URL never echoed; failure output is sanitized before printing.
#   7. Append-only ledger with git HEAD, per-file sha256, timestamp, outcome.
#
# Usage:
#   # 1. back up and VERIFY the backup is restorable
#   #    pg_dump "$SUPABASE_DB_URL" -Fc -f avenize-pre-convergence.dump
#   #    pg_restore --list avenize-pre-convergence.dump >/dev/null   # sanity
#   # 2. review + approve the set once
#   #    python3 scripts/plan_migration_convergence.py
#   #    python3 scripts/approve_convergence_plan.py
#   # 3. rehearse
#   scripts/apply_convergence_plan.sh --dry-run
#   # 4. apply
#   SUPABASE_DB_URL=... BACKUP_CONFIRMED=yes scripts/apply_convergence_plan.sh
#   # 5. verify
#   scripts/verify_live_db.sh
#   APP_URL=https://app.avenize.com scripts/verify-production.sh
#
# Requires: psql, python3.

set -uo pipefail
cd "$(dirname "$0")/.."

# All preflights must inspect the exact same candidate documents as the validator.
# This also lets hermetic tests use a disposable candidate fixture without
# weakening or rewriting the committed human approval snapshot.
PLAN_PATH="${PLAN_FILE:-supabase/contract/convergence_plan.json}"
APPROVED_PATH="${APPROVED_FILE:-supabase/contract/convergence_plan.approved.json}"

LEDGER="supabase/convergence_apply_ledger.txt"
DRY_RUN=0
[ "${1:-}" = "--dry-run" ] && DRY_RUN=1

# ---- validate the plan (fail-closed) ----------------------------------------
VAL_OUT=$(mktemp); VAL_ERR=$(mktemp)
trap 'rm -f "$VAL_OUT" "$VAL_ERR"' EXIT

python3 scripts/validate_convergence_plan.py --verify-live >"$VAL_OUT" 2>"$VAL_ERR"
VAL_RC=$?
if [ "$VAL_RC" -ne 0 ]; then
  echo "ERROR: convergence plan failed validation (exit $VAL_RC). Nothing applied." >&2
  cat "$VAL_ERR" >&2
  echo "Hint: python3 scripts/plan_migration_convergence.py && python3 scripts/approve_convergence_plan.py" >&2
  exit "$VAL_RC"
fi

mapfile -t SET < "$VAL_OUT"

# The validator permits an empty set only with independent live proof, so
# reaching here with an empty set means convergence is CONFIRMED, not unknown.
if [ "${#SET[@]}" -eq 0 ]; then
  echo "Database independently confirmed converged — no migrations to apply."
  exit 0
fi

# ---- ordering preflight (fail-closed) ---------------------------------------
# Validating the *membership* of the set is not enough. A closure may ALTER a
# column that an earlier-in-the-set file creates; if the creator is ordered
# after the consumer, the ALTER raises 42703 and aborts the apply partway
# through. `business_entitlements.feature` is exactly that shape. Run the
# static order check before anything touches the database.
ORDER_OUT=$(mktemp)
trap 'rm -f "$VAL_OUT" "$VAL_ERR" "$ORDER_OUT"' EXIT
if ! python3 scripts/check_convergence_order_dependencies.py --plan "$PLAN_PATH" >"$ORDER_OUT" 2>&1; then
  echo "ERROR: convergence set has an unsafe ALTER-before-CREATE ordering. Nothing applied." >&2
  cat "$ORDER_OUT" >&2
  exit 4
fi
cat "$ORDER_OUT"

# Enforce SQL table dependencies on the live APPLY path, not only in CI.
COVER_OUT=$(mktemp)
ATOMIC_OUT=""
AUTH_OUT=""
trap 'rm -f "$VAL_OUT" "$VAL_ERR" "$ORDER_OUT" "$COVER_OUT" "$ATOMIC_OUT" "$AUTH_OUT"' EXIT
if ! python3 scripts/check_reviewed_set_table_coverage.py --plan "$PLAN_PATH" >"$COVER_OUT" 2>&1; then
  echo "ERROR: reviewed set has unresolved SQL table dependencies. Nothing applied." >&2
  cat "$COVER_OUT" >&2
  exit 4
fi
cat "$COVER_OUT"

# The exact candidate must also remain transaction-safe and preserve the final
# tenant authorization invariant after every later grant/definition is applied.
ATOMIC_OUT=$(mktemp)
if ! python3 scripts/check_apply_atomicity.py --plan "$PLAN_PATH" >"$ATOMIC_OUT" 2>&1; then
  echo "ERROR: candidate apply set is not transaction-safe. Nothing applied." >&2
  cat "$ATOMIC_OUT" >&2
  exit 4
fi
cat "$ATOMIC_OUT"
AUTH_OUT=$(mktemp)
if ! APPROVED_FILE="$APPROVED_PATH" python3 scripts/check_final_authorization_state.py >"$AUTH_OUT" 2>&1; then
  echo "ERROR: final-state tenant authorization check failed. Nothing applied." >&2
  cat "$AUTH_OUT" >&2
  exit 4
fi
cat "$AUTH_OUT"

echo "Reviewed convergence set (${#SET[@]} migrations):"
for m in "${SET[@]}"; do echo "  $m"; done

if [ "$DRY_RUN" = "1" ]; then
  echo
  echo "DRY RUN — validated, nothing applied."
  exit 0
fi

# ---- guard rails (before any database connection) ---------------------------

if [ -z "${SUPABASE_DB_URL:-}" ]; then
  echo "ERROR: set SUPABASE_DB_URL (never echo it into logs or chat)." >&2
  exit 2
fi

if [ "${BACKUP_CONFIRMED:-}" != "yes" ]; then
  cat >&2 <<'EOF'
ERROR: refusing to apply without a confirmed restorable backup.

BACKUP_CONFIRMED=yes is an ACKNOWLEDGEMENT, not proof. Before setting it:
  pg_dump "$SUPABASE_DB_URL" -Fc -f avenize-pre-convergence.dump
  pg_restore --list avenize-pre-convergence.dump >/dev/null   # verify it loads
  # or Supabase Dashboard -> Project Settings -> Database -> Backups -> Create

This guard exists because a migration that succeeds on a fresh database can
still conflict with hand-managed production objects or data.
EOF
  exit 3
fi

# ---- sanitize any captured output before printing ---------------------------
# Redact the connection URL and any embedded password so a failure can never
# leak credentials into logs, PR comments or chat.
sanitize() { # reads stdin
  local url="${SUPABASE_DB_URL:-}"
  # python3 - with a heredoc consumed the diagnostic input stream.
  # The -c form leaves redirected stdin available to sys.stdin.read().
  SANITIZE_URL="$url" python3 -c "$(cat <<'PY'
import os, re, sys
url = os.environ.get("SANITIZE_URL", "")
data = sys.stdin.read()
if url:
    data = data.replace(url, "<SUPABASE_DB_URL>")
    m = re.sub(r"://([^:/@]+):([^@/]+)@", r"://\1:<REDACTED>@", url)
    if m != url:
        data = data.replace(m, "<SUPABASE_DB_URL>")
    host = re.sub(r"^.*@", "", url).split("/")[0]
    if host:
        data = data.replace(host, "<db-host>")
data = re.sub(r"(password|pwd)=\S+", r"\1=<REDACTED>", data, flags=re.I)
sys.stdout.write(data)
PY
)"
}

# ---- apply, stop on first failure -------------------------------------------

HEAD=$(git rev-parse --short HEAD 2>/dev/null || echo unknown)
{
  echo "# convergence apply ledger"
  echo "# git HEAD: $HEAD"
  echo "# started: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "# plan validated against convergence_plan.approved.json (sha256-pinned)"
} >> "$LEDGER"

applied=0
for m in "${SET[@]}"; do
  out=$(mktemp)
  sha=$(python3 -c "import hashlib,sys;print(hashlib.sha256(open(sys.argv[1],'rb').read()).hexdigest()[:12])" "supabase/migrations/$m")
  # --single-transaction makes each FILE atomic: a statement that fails midway
  # rolls back the whole file, so a FAILED file cannot leave earlier statements
  # committed while the ledger records it as not applied. Without it a partial
  # file commits and the ledger's "applied N of M" count understates what reached
  # the database - the partial-state gap the owner flagged for item 11.
  # Every reviewed migration is transaction-safe (no CONCURRENTLY / ADD VALUE /
  # VACUUM / CREATE DATABASE, no in-file transaction control).
  if psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 -q --single-transaction -f "supabase/migrations/$m" >"$out" 2>&1; then
    echo "OK   $m"
    echo "APPLIED $m sha256:$sha" >> "$LEDGER"
    applied=$((applied+1))
  else
    rc=$?
    echo "FAIL $m (sha256:$sha, psql exit $rc)" >&2
    sanitize <"$out" | tail -12 >&2
    # Distinguish the two failure classes. They are NOT equivalent, and claiming
    # certainty about a dropped connection is the same error as claiming a
    # partial file was clean.
    #   psql exit 3 = SQL error under ON_ERROR_STOP -> --single-transaction
    #                 rolled the whole file back: it definitively did not land.
    #   psql exit 1/2 = psql fatal or CONNECTION lost. The client cannot know
    #                 whether the COMMIT was applied server-side, so the state
    #                 is INDETERMINATE and MUST be reconciled against live.
    case "$rc" in
      3)
        echo "FAILED     $m  sha256:$sha  psql_exit=3 cause=sql_error" >> "$LEDGER"
        echo "STATE      $m rolled back atomically - did NOT reach the database." >> "$LEDGER"
        echo "STATE      Re-run this file IN FULL when unblocked; no part of it landed." >> "$LEDGER"
        echo "" >> "$LEDGER"
        echo "$m failed with a SQL error and was rolled back atomically - no part of it reached the database." >&2
        ;;
      *)
        echo "FAILED     $m  sha256:$sha  psql_exit=$rc cause=indeterminate" >> "$LEDGER"
        echo "STATE      $m UNKNOWN whether it committed (connection/psql failure). Do NOT" >> "$LEDGER"
        echo "STATE      assume rollback. Reconcile the live schema with" >> "$LEDGER"
        echo "STATE      scripts/probe_convergence_state.py BEFORE re-running this file." >> "$LEDGER"
        echo "" >> "$LEDGER"
        echo "$m failed with psql exit $rc (connection loss or fatal) - the state is" >&2
        echo "INDETERMINATE: the client cannot know whether the commit was applied." >&2
        echo "Do NOT assume it rolled back. Reconcile the live schema with" >&2
        echo "scripts/probe_convergence_state.py BEFORE re-running this file." >&2
        ;;
    esac
    echo "HALTED on first failure after $applied/${#SET[@]} migrations." >&2
    echo "Do NOT continue blindly. Inspect the actual database state with" >&2
    echo "scripts/probe_convergence_state.py, then either patch the migration or" >&2
    echo "record the item as BLOCKED with cause." >&2
    rm -f "$out"
    exit 5
  fi
  rm -f "$out"
done

echo "" >> "$LEDGER"
echo "COMPLETED $applied/${#SET[@]} at git $HEAD" >> "$LEDGER"
echo "" >> "$LEDGER"

echo
echo "Applied $applied/${#SET[@]} migrations. Ledger: $LEDGER"
echo "Next: scripts/verify_live_db.sh && APP_URL=https://app.avenize.com scripts/verify-production.sh"
