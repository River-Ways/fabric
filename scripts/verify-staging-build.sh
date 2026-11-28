#!/usr/bin/env bash
# Consolidated free staging verification. This script never deploys or writes
# to Supabase. Cloudflare Workers Preview deployment is a separate build step.
set -euo pipefail

echo "== Avenize frontend checks =="
# Audit the committed lockfile after npm ci. Never mutate candidate dependencies
# during verification: the exact SHA must be the dependency tree reviewed and committed.
npm audit --json > /tmp/avenize-npm-audit.json || true
node scripts/report-npm-audit.mjs /tmp/avenize-npm-audit.json --fail-high

npm run lint
echo "== Accessible-name diagnostic inventory (non-blocking listing; the blocking unit test still runs below) =="
node scripts/check-accessible-button-names.mjs --list || true
npm run test:unit -- --pool=threads --maxWorkers=2 --reporter=dot
npm run test:ui-contract
npm run perf:test
npm run avenize:localization:format-gate
npm run avenize:brand:check
npm run avenize:ui:constitution

echo "== Avenize production build and static release checks =="
npm run build
CLOUDFLARE_PREVIEW_BUILD=1 npm run verify:cloudflare-build
npm run verify:cloudflare-config

echo "== Rust shared-core verification (pinned toolchain) =="
if ! command -v cargo >/dev/null 2>&1; then
  command -v curl >/dev/null 2>&1 || {
    echo "::error::curl is required to install the pinned Rust toolchain."
    exit 1
  }
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs \
    | sh -s -- -y --profile minimal --default-toolchain 1.95.0
  # shellcheck disable=SC1091
  . "$HOME/.cargo/env"
fi
rustup component add rustfmt clippy
cargo fmt --all -- --check
cargo clippy --workspace --all-targets -- -D warnings
cargo test --workspace --locked

echo "== Install pinned user-space PostgreSQL 15 and Erlang/OTP 29 =="
command -v curl >/dev/null 2>&1 || { echo "::error::curl is required for the free user-space runtime."; exit 1; }
command -v sha256sum >/dev/null 2>&1 || { echo "::error::sha256sum is required to verify runtime downloads."; exit 1; }
MAMBA_BIN=/tmp/avenize-micromamba
curl -fsSL https://github.com/mamba-org/micromamba-releases/releases/download/2.10.0-0/micromamba-linux-64 -o "$MAMBA_BIN"
printf '%s  %s\n' '701f39c06f8e6a670a0e186c8479b9e5c0502a2f0cda6cef65d83bdd2875e8bd' "$MAMBA_BIN" | sha256sum -c -
chmod +x "$MAMBA_BIN"
export MAMBA_ROOT_PREFIX=/tmp/avenize-mamba
"$MAMBA_BIN" create --yes --prefix /tmp/avenize-runtime --channel conda-forge postgresql=15 erlang=29.0.6
export PATH="/tmp/avenize-runtime/bin:$PATH"
echo "PostgreSQL runtime: $(postgres --version)"
echo "Erlang/OTP runtime: $(erl -noshell -eval 'io:format("~s~n", [erlang:system_info(otp_release)]), halt().')"
curl -fsSL https://github.com/erlang/rebar3/releases/download/3.28.0/rebar3 -o /tmp/avenize-runtime/bin/rebar3
printf '%s  %s\n' '5a28b1cca082d3b023ec0f5df9d9f9d52557036c6f2a21c1ffa11b93a984dd42' /tmp/avenize-runtime/bin/rebar3 | sha256sum -c -
chmod +x /tmp/avenize-runtime/bin/rebar3
rebar3 --version

echo "== Fresh PostgreSQL migration replay and RLS attack suite =="
PGDATA=/tmp/avenize-pgdata
rm -rf "$PGDATA"
initdb -D "$PGDATA" -U postgres --auth=trust --no-locale --encoding=UTF8
pg_ctl -D "$PGDATA" -l /tmp/avenize-postgres.log -o "-h 127.0.0.1 -p 55432" -w start
trap 'pg_ctl -D "$PGDATA" -m fast -w stop >/dev/null 2>&1 || true' EXIT
export PGHOST=127.0.0.1 PGPORT=55432 PGUSER=postgres PGSSLMODE=disable
createdb test_avenize
export PGDATABASE=test_avenize
psql -v ON_ERROR_STOP=1 -f tests/database/ci_shim.sql

migration_count=0
while IFS= read -r migration; do
  migration_count=$((migration_count + 1))
  if ! psql -v ON_ERROR_STOP=1 -q -f "$migration" >/tmp/avenize-migration.log 2>&1; then
    echo "::error::Migration failed: $migration"
    cat /tmp/avenize-migration.log
    exit 1
  fi
done < <(find supabase/migrations -maxdepth 1 -type f -name '*.sql' | sort)
echo "Fresh PostgreSQL 15 replay passed: $migration_count migrations."

search_path_count="$(psql -Atqc "SELECT count(*) FROM pg_proc p WHERE p.oid IN ('public.get_current_staff()'::regprocedure, 'public.emit_business_event(uuid,text,text,uuid,jsonb,jsonb,text,uuid,text,numeric)'::regprocedure) AND p.prosecdef AND EXISTS (SELECT 1 FROM unnest(COALESCE(p.proconfig, ARRAY[]::text[])) AS setting(value) WHERE regexp_replace(setting.value, '[[:space:]]', '', 'g') = 'search_path=public,pg_temp');")"
if [ "$search_path_count" != "2" ]; then
  echo "::error::Expected two SECURITY DEFINER functions with pinned search_path=public,pg_temp; found $search_path_count."
  exit 1
fi
echo "SECURITY_DEFINER_SEARCH_PATH_PASS"

psql -v ON_ERROR_STOP=1 -c "SELECT count(*) AS businesses FROM public.businesses; SELECT count(*) AS staff FROM public.staff;"
for test_sql in \
  tests/database/04_rls_attack_suite.sql \
  tests/database/17_money_table_write_lockdown.sql \
  tests/database/08_security_event_isolation.sql \
  tests/database/10_reporting_structure_tenant_guard.sql \
  tests/database/11_requisition_portal_tenant_guard.sql \
  tests/database/12_timesheet_decision_guard.sql \
  tests/database/13_internal_writer_reachability.sql \
  tests/database/14_event_bus_duplicate_processing.sql \
  tests/database/16_cross_module_journeys.sql; do
  echo "RUN $test_sql"
  psql -v ON_ERROR_STOP=1 -f "$test_sql"
done
if [ "${AVENIZE_RUN_PAYMENT_TESTS:-0}" = "1" ]; then
  echo "RUN tests/database/06_payment_e2e_closeout.sql (explicit final owner-authorized verification)"
  psql -v ON_ERROR_STOP=1 -f tests/database/06_payment_e2e_closeout.sql
else
  echo "SKIP tests/database/06_payment_e2e_closeout.sql — held until final explicit owner authorization."
fi
PSQL="psql -U postgres" bash tests/database/15_event_bus_concurrent_dispatch.sh test_avenize
python3 scripts/check_rpc_authorization.py
echo "FRESH_POSTGRES_MIGRATION_AND_RLS_SUITE_PASS"

echo "== Erlang/OTP BEAM runtime verification =="
export ERL_FLAGS="+S 2:2"
(cd runtime/beam && rebar3 compile && rebar3 eunit)
echo "ERLANG_EUNIT_PASS"
pg_ctl -D "$PGDATA" -m fast -w stop
trap - EXIT

echo "STAGING_SOURCE_VERIFICATION_COMPLETE"
