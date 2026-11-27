#!/usr/bin/env bash
# Consolidated free staging verification. This script never deploys or writes
# to Supabase. Cloudflare Workers Preview deployment is a separate build step.
set -euo pipefail

echo "== Avenize frontend checks =="
npm audit --json > /tmp/avenize-npm-audit-before.json || true
node scripts/report-npm-audit.mjs /tmp/avenize-npm-audit-before.json
npm audit fix --ignore-scripts
git diff --stat -- package.json package-lock.json
git diff -- package.json package-lock.json
npm audit --json > /tmp/avenize-npm-audit-after.json || true
node scripts/report-npm-audit.mjs /tmp/avenize-npm-audit-after.json --fail-high

npm run lint
npm run test:unit -- --pool=threads --maxWorkers=2 --reporter=dot -- --pool=threads --maxWorkers=2 --reporter=dot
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

echo "== Fresh PostgreSQL migration replay and RLS attack suite =="
if [ "$(id -u)" -eq 0 ] && command -v apt-get >/dev/null 2>&1; then
  if apt-get update -qq; then
    PG_VERSION=""
    if apt-get install -y -qq postgresql-15 postgresql-client-15 postgresql-contrib-15; then
      PG_VERSION="15"
    elif apt-get install -y -qq postgresql postgresql-client postgresql-contrib; then
      PG_VERSION="$(find /usr/lib/postgresql -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort -V | tail -1)"
    fi

    if [ -n "$PG_VERSION" ] && command -v pg_ctlcluster >/dev/null 2>&1; then
      pg_ctlcluster "$PG_VERSION" main start
      runuser -u postgres -- psql -v ON_ERROR_STOP=1 -c "ALTER ROLE postgres WITH PASSWORD 'postgres';"
      runuser -u postgres -- createdb test_avenize
      export PGPASSWORD=postgres PGHOST=127.0.0.1 PGPORT=5432 PGUSER=postgres PGDATABASE=test_avenize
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
      echo "Fresh PostgreSQL $PG_VERSION replay passed: $migration_count migrations."

      psql -v ON_ERROR_STOP=1 -c "SELECT count(*) AS businesses FROM public.businesses; SELECT count(*) AS staff FROM public.staff;"
      for test_sql in \
        tests/database/04_rls_attack_suite.sql \
        tests/database/17_money_table_write_lockdown.sql \
        tests/database/06_payment_e2e_closeout.sql \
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
      PSQL="psql -U postgres" bash tests/database/15_event_bus_concurrent_dispatch.sh test_avenize
      python3 scripts/check_rpc_authorization.py
      echo "FRESH_POSTGRES_MIGRATION_AND_RLS_SUITE_PASS"
    else
      echo "::warning::PostgreSQL server could not be installed; migration replay and RLS tests remain unverified."
    fi

    if apt-get install -y -qq erlang-base erlang-dev erlang-eunit rebar3; then
      (cd runtime/beam && rebar3 compile && rebar3 eunit)
      echo "ERLANG_EUNIT_PASS"
    else
      echo "::warning::Erlang/OTP toolchain could not be installed in this build image; the pinned Dockerfile test remains required."
    fi
  else
    echo "::warning::Package repositories unavailable; PostgreSQL and Erlang runtime tests were not run."
  fi
else
  echo "::warning::This build image cannot install PostgreSQL/Erlang; database replay and BEAM EUnit remain unverified."
fi

echo "STAGING_SOURCE_VERIFICATION_COMPLETE"
