#!/usr/bin/env bash
#
# Avenize zero-cost local CI verification route.
#
# Why this exists
# ---------------
# GitHub-hosted runner allocation is blocked because the account's included
# Actions allowance is exhausted (jobs report runner_id=0 with zero steps, so
# their red conclusion is NOT a test result — see
# docs/operations/CI_RUNNER_OUTAGE_EVIDENCE_2026-10-08.md). Until allocation
# returns, the only way to obtain real evidence for a commit is to run the same
# commands CI runs, locally, and record the outcomes. This script is that route.
#
# It runs the exact commands from .github/workflows/ci.yml (and the related
# gates) and prints a single PASS/FAIL/SKIP/BLOCKED table so the result is
# reproducible and reviewable rather than a series of ad-hoc shell invocations.
#
# It never weakens a gate: every command is the one CI uses. A missing
# prerequisite is reported as BLOCKED (with the reason), never as PASS.
#
# Usage
#   scripts/verify-local-ci.sh                 # source + unit + build gates
#   scripts/verify-local-ci.sh --with-db       # also run migrations + DB suites
#   scripts/verify-local-ci.sh --with-ux       # also run the Playwright UX gate
#   scripts/verify-local-ci.sh --all           # --with-db --with-ux
#   scripts/verify-local-ci.sh --pre-payment # all gates except payment-specific DB test
#   scripts/verify-local-ci.sh --quick         # source gates only, no build/unit
#
# Environment
#   EVIDENCE_DIR   where per-gate logs are written (default .artifacts/local-ci)
#   SKIP_INSTALL=1     assume node_modules is present
#   SKIP_PW_INSTALL=1  assume Playwright browsers are present
#   DENO_BIN       explicit path to a deno binary for the edge-function gate
#
# Deno is free/open-source. To unblock the edge-function gate at no cost:
#   npm i deno            # then DENO_BIN=./node_modules/.bin/deno, or it is auto-detected
#
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

EVIDENCE_DIR="${EVIDENCE_DIR:-$ROOT/.artifacts/local-ci}"
mkdir -p "$EVIDENCE_DIR"
SUMMARY="$EVIDENCE_DIR/summary.tsv"
: > "$SUMMARY"

WITH_DB=0
WITH_UX=0
QUICK=0
EXCLUDE_PAYMENT=0
for arg in "$@"; do
  case "$arg" in
    --with-db) WITH_DB=1 ;;
    --with-ux) WITH_UX=1 ;;
    --all) WITH_DB=1; WITH_UX=1 ;;
    --pre-payment) WITH_DB=1; WITH_UX=1; EXCLUDE_PAYMENT=1 ;;
    --exclude-payment) EXCLUDE_PAYMENT=1 ;;
    --quick) QUICK=1 ;;
    -h|--help) sed -n '2,40p' "$0"; exit 0 ;;
    *) echo "unknown flag: $arg" >&2; exit 2 ;;
  esac
done

# ---- result bookkeeping -----------------------------------------------------
declare -a ROWS
record() { # status, name, note
  ROWS+=("$1|$2|$3")
  printf '%s\t%s\t%s\n' "$1" "$2" "$3" >> "$SUMMARY"
}

# run_gate <name> <logname> <command...>
# PASS on exit 0, FAIL otherwise. Output is captured, never suppressed silently.
run_gate() {
  local name="$1"; shift
  local logname="$1"; shift
  local log="$EVIDENCE_DIR/$logname.log"
  echo "── $name"
  if "$@" > "$log" 2>&1; then
    record PASS "$name" "$logname.log"
  else
    record FAIL "$name" "$logname.log (exit $?)"
  fi
}

blocked() { record BLOCKED "$1" "$2"; }
skipped() { record SKIP "$1" "$2"; }

has() { command -v "$1" >/dev/null 2>&1; }

echo "Avenize local CI verification"
echo "  commit: $(git rev-parse --short HEAD 2>/dev/null || echo unknown)"
echo "  evidence: $EVIDENCE_DIR"
echo

# ---- prerequisites ----------------------------------------------------------
if ! has node || ! has npm; then
  echo "FATAL: node/npm are required." >&2
  exit 2
fi

if [ "${SKIP_INSTALL:-0}" != "1" ]; then
  echo "── dependency install (npm ci)"
  if npm ci --no-audit --no-fund > "$EVIDENCE_DIR/install.log" 2>&1; then
    record PASS "dependency install" "install.log"
  else
    record FAIL "dependency install" "install.log"
    echo "Dependencies failed to install; aborting." >&2
    printf '%s\n' "${ROWS[@]}"
    exit 1
  fi
fi

# Vite inlines these at build time; the UX suites use CI's placeholder values.
export VITE_SUPABASE_URL="${VITE_SUPABASE_URL:-https://example.supabase.co}"
export VITE_SUPABASE_ANON_KEY="${VITE_SUPABASE_ANON_KEY:-ci-test-key}"

# ---- source-level gates (always) -------------------------------------------
run_gate "typecheck"            "typecheck"            npm run typecheck
run_gate "lint"                 "lint"                 npm run lint
run_gate "security:all"         "security"             npm run security:all
run_gate "infrastructure security" "infrastructure-security" node scripts/security/audit-infrastructure.mjs
run_gate "discovery contract" "discovery-contract" python3 scripts/verify_discovery_contract.py
run_gate "schema drift"         "schema-drift"         python3 scripts/check_schema_drift.py
run_gate "session lifecycle"    "session-lifecycle"    python3 scripts/check_session_lifecycle.py
run_gate "design constitution"  "design-constitution"  python3 scripts/check_design_constitution.py
run_gate "ui constitution"      "ui-constitution"      python3 scripts/check_ui_constitution.py
run_gate "anti-slop"            "anti-slop"            npm run avenize:anti-slop
run_gate "design skill stack"   "design-skill-stack"   npm run avenize:design:skill-stack
run_gate "agent harness"        "agent-harness"        node scripts/agent-harness-gate.mjs
run_gate "ci burn budget"       "ci-burn"              node scripts/check-ci-burn-budget.mjs
run_gate "local CI parity"      "local-ci-parity"      python3 scripts/check_local_ci_parity.py
run_gate "ui contract"          "ui-contract"          npm run test:ui-contract
run_gate "localization catalog" "localization-catalog" npm run avenize:localization:gate
run_gate "localization format"  "localization-format"  npm run avenize:localization:format-gate
run_gate "governance contracts" "governance-contracts" npm run avenize:governance:contracts
run_gate "closure ledger ids"   "closure-ledger-ids"   npm run avenize:closure-ledger

# ---- edge functions (needs deno; CI installs it) ----------------------------
# Deno may be installed without being on PATH (the npm-distributed binary lives
# under node_modules/.bin). Accept an explicit DENO_BIN, a PATH deno, or a local
# npm install so the edge-function gate is not needlessly BLOCKED.
deno_path=""
if [ -n "${DENO_BIN:-}" ] && [ -x "$DENO_BIN" ]; then deno_path="$DENO_BIN"
elif command -v deno >/dev/null 2>&1; then deno_path="$(command -v deno)"
else
  for cand in "$ROOT/node_modules/.bin/deno" "$HOME/node_modules/.bin/deno" "$ROOT/.artifacts/deno/bin/deno"; do
    if [ -x "$cand" ]; then deno_path="$cand"; break; fi
  done
fi
if [ -n "$deno_path" ]; then
  export PATH="$(dirname "$deno_path"):$PATH"
  run_gate "edge functions" "edge-functions" bash scripts/check_edge_functions.sh
else
  blocked "edge functions" "deno not installed (set DENO_BIN, or 'npm i deno'; CI uses denoland/setup-deno@v2)"
fi

if [ "$QUICK" != "1" ]; then
  run_gate "unit tests" "unit" npm run test:unit
  run_gate "production build" "build" npm run build
fi

# ---- database gates (needs docker + psql) -----------------------------------
if [ "$WITH_DB" = "1" ]; then
  if ! has docker || ! has psql; then
    blocked "database suites" "docker and/or psql not available"
  elif ! docker info >/dev/null 2>&1 && ! sudo docker info >/dev/null 2>&1; then
    blocked "database suites" "docker daemon not running"
  else
    DOCKER="docker"
    docker info >/dev/null 2>&1 || DOCKER="sudo docker"
    PGNAME="avenize-local-ci-pg"
    PGPORT="${PGPORT:-55432}"
    $DOCKER rm -f "$PGNAME" >/dev/null 2>&1
    echo "── postgres:15 test container"
    if $DOCKER run -d --name "$PGNAME" \
         -e POSTGRES_USER=postgres -e POSTGRES_PASSWORD=postgres \
         -e POSTGRES_DB=test_avenize -p "${PGPORT}:5432" postgres:15 \
         > "$EVIDENCE_DIR/pg-start.log" 2>&1; then
      for _ in $(seq 1 30); do
        $DOCKER exec "$PGNAME" pg_isready -U postgres >/dev/null 2>&1 && break
        sleep 2
      done
      export PGHOST=localhost PGUSER=postgres PGPASSWORD=postgres PGDATABASE=test_avenize PGPORT
      run_gate "ci_shim" "db-shim" psql -v ON_ERROR_STOP=1 -q -f tests/database/ci_shim.sql
      run_gate "migrations apply" "db-migrations" python3 scripts/check_migration_apply.py
      db_specs=(
        04_rls_attack_suite
        17_money_table_write_lockdown
        18_auth_rate_limit_rpc_lockdown
        19_public_legacy_rpc_lockdown
        20_quote_portal_contract
        20_platform_error_ingest_scope
        21_passkey_rate_limit_rpc
        22_signature_token_expiry_state_guard
        23_public_schema_create_lockdown
        08_security_event_isolation
        09_trigger_field_resolution
        25_staff_active_flag_consistency
        26_staff_active_flag_migration_reconcile
        27_handoff_authorization
        28_channel_messaging_authorization
        29_live_chat_read
        30_export_authorization
        31_staff_directory_privacy
        32_tenant_rpc_authorization
        33_unprotected_table_rls
        34_rls_policy_closure
        35_reports_scope_boundary
        36_notification_email_canonical_route
        37_departments_duplicate_column_guard
        38_notification_recipient_tenant
        39_notification_read_confidentiality
        40_export_runtime_context
        41_multi_user_journeys
        42_written_column_runtime
        43_copilot_read_confidentiality
        44_offboard_actor_business_scope
        45_privileged_function_exposure_closure
        46_subscription_entitlement_activation
        47_verified_payment_entitlement_journey
        # CL-49: the authorization matrix for the NULL-contract tenant guard.
        # Asserts every affected group (own/other/nonexistent/anon) and the
        # scheduler-forgery vectors, with a negative control that re-injects the
        # original guard and fails.
        48_tenant_guard_null_contract
        # Previously orphaned. `14_operational_business_graph_e2e` is the only
        # suite that exercises create_invoice() end-to-end; it was invoked by
        # nothing, so the P1 NULL-contract defect in the injected tenant guard
        # passed both a 66-gate local matrix and a green CI. `scripts/
        # discover_database_suites.py` now fails the build if any suite on disk
        # is invoked by nothing, and these are the runnable ones it found.
        05_capture_attachment_e2e
        05_global_business_structure_integrity
        05_redteam_hardening
        06_subscription_entitlement_attack_suite
        07_payment_ledger_attack_suite
        09_ads_live_readiness_readonly
        14_operational_business_graph_e2e
        36_platform_activity_emitter_security
        37_payment_investigation_rpc_access
        38_security_audit_integrity
        39_platform_ops_dashboard_rpc_access
        43_ads_paddle_readiness_readonly
        43_copilot_read_confidentiality
      )
      # Payment suites are the final workstream, so --pre-payment defers them as
      # a group. Keeping them out of db_specs entirely (as before) meant
      # `--with-db` silently never ran three suites ci.yml's database-tests job
      # does run, so a local "0 FAIL" could not be compared to CI. Enumerate
      # every suite ci.yml runs, and defer the payment ones together.
      if [ "$EXCLUDE_PAYMENT" != "1" ]; then
        db_specs+=(
          06_payment_e2e_closeout
          07_paystack_atomic_settlement
          08_invoice_payment_constraint_alignment
          42_paddle_atomic_settlement
        )
      else
        skipped "db:06_payment_e2e_closeout" "deferred by --pre-payment; payment verification is the final workstream"
        skipped "db:07_paystack_atomic_settlement" "deferred by --pre-payment; payment verification is the final workstream"
        skipped "db:08_invoice_payment_constraint_alignment" "deferred by --pre-payment; payment verification is the final workstream"
        skipped "db:42_paddle_atomic_settlement" "deferred by --pre-payment; payment verification is the final workstream"
      fi
      for spec in "${db_specs[@]}"; do
        run_gate "db:$spec" "db-$spec" \
          psql -v ON_ERROR_STOP=1 -q -f "tests/database/$spec.sql"
      done

      # Keep focused regressions in the same zero-cost local database gate.
      run_gate "db:24_sso_provider_lookup_return" "db-24_sso_provider_lookup_return" \
        psql -v ON_ERROR_STOP=1 -q -f "tests/database/24_sso_provider_lookup_return.sql"
    else
      blocked "database suites" "could not start postgres:15 container (see pg-start.log)"
    fi
  fi
fi

# ---- UX gate (needs Playwright browsers) ------------------------------------
if [ "$WITH_UX" = "1" ]; then
  if [ "${SKIP_PW_INSTALL:-0}" != "1" ]; then
    npx playwright install chromium webkit > "$EVIDENCE_DIR/pw-install.log" 2>&1 \
      || blocked "playwright install" "see pw-install.log"
  fi
  run_gate "ux gate" "ux" npx playwright test \
    tests/ux/accessibility.spec.ts \
    tests/ux/keyboard-navigation.spec.ts \
    tests/ux/error-messages.spec.ts \
    tests/ux/tap-targets.spec.ts \
    tests/ux/empty-states.spec.ts \
    tests/ux/visual-regression.spec.ts \
    tests/ux/gap-fill-modules.spec.ts \
    tests/ux/module-gate.spec.ts \
    tests/ux/auth-matrix.spec.ts
fi

# SSO provider lookup source contract is independent of database availability.
run_gate "security:sso-provider-lookup" "security-sso-provider-lookup" node scripts/security/audit-sso-provider-lookup.mjs

# ---- summary ----------------------------------------------------------------
echo
echo "════════════════════════════════════════════════════════════════"
printf '%-8s %s\n' "STATUS" "GATE"
echo "────────────────────────────────────────────────────────────────"
fail=0
for row in "${ROWS[@]}"; do
  IFS='|' read -r status name note <<< "$row"
  printf '%-8s %s' "$status" "$name"
  [ -n "$note" ] && printf '  (%s)' "$note"
  echo
  [ "$status" = "FAIL" ] && fail=1
done
echo "════════════════════════════════════════════════════════════════"
echo "evidence: $EVIDENCE_DIR"
if [ "$fail" = "1" ]; then
  echo "RESULT: FAIL — at least one executed gate failed."
  exit 1
fi
if grep -q '^BLOCKED' "$SUMMARY"; then
  echo "RESULT: PASS with BLOCKED entries — executed gates passed; see reasons above."
  exit 0
fi
echo "RESULT: PASS — every executed gate passed."
