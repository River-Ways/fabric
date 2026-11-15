#!/usr/bin/env bash
set -euo pipefail

# The migration checker must accept the CI shim's pristine public schema,
# reject arbitrary pre-existing application objects (not just two sentinel
# tables), and accept the database again after each fixture is removed.
python3 scripts/check_migration_apply.py --check-only

expect_blocked() {
  local fixture="$1"
  local output
  if output=$(python3 scripts/check_migration_apply.py --check-only 2>&1); then
    echo "FAIL: freshness guard accepted pre-existing ${fixture}"
    exit 1
  fi
  if [[ "$output" != *"already contains application objects"* ]]; then
    echo "FAIL: freshness guard did not reject ${fixture} for the expected reason"
    printf '%s\\n' "$output"
    exit 1
  fi
  echo "PASS: freshness guard rejected pre-existing ${fixture}"
}

psql -v ON_ERROR_STOP=1 -c 'CREATE TABLE public.__migration_freshness_probe (id integer);'
expect_blocked "table"
psql -v ON_ERROR_STOP=1 -c 'DROP TABLE public.__migration_freshness_probe;'

psql -v ON_ERROR_STOP=1 -c "CREATE TYPE public.__migration_freshness_probe AS ENUM ('present');"
expect_blocked "enum"
psql -v ON_ERROR_STOP=1 -c 'DROP TYPE public.__migration_freshness_probe;'

psql -v ON_ERROR_STOP=1 -c 'CREATE FUNCTION public.__migration_freshness_probe() RETURNS integer LANGUAGE sql IMMUTABLE AS $$ SELECT 1 $$;'
expect_blocked "function"
psql -v ON_ERROR_STOP=1 -c 'DROP FUNCTION public.__migration_freshness_probe();'

python3 scripts/check_migration_apply.py --check-only
psql -v ON_ERROR_STOP=1 -c 'CREATE TYPE public.__migration_freshness_probe AS (value integer);'
expect_blocked "standalone composite type"
psql -v ON_ERROR_STOP=1 -c 'DROP TYPE public.__migration_freshness_probe;'

# Only the exact zero-argument shim function is exempt.
psql -v ON_ERROR_STOP=1 -c 'CREATE FUNCTION public.update_updated_at_column(integer) RETURNS integer LANGUAGE sql IMMUTABLE AS $$ SELECT $1 $$;'
expect_blocked "overloaded shim-name function"
psql -v ON_ERROR_STOP=1 -c 'DROP FUNCTION public.update_updated_at_column(integer);'

python3 scripts/check_migration_apply.py --check-only
echo "PASS: migration freshness guard accepted the clean database after fixture cleanup."
