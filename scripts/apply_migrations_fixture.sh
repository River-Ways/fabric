#!/usr/bin/env bash
# apply_migrations_fixture.sh — NON-PRODUCTION migration fixture utility.
#
# The historical apply_migrations_live.sh behaviour, preserved ONLY for
# disposable local databases. Hard target isolation is enforced before any
# connection is attempted: a production-looking host, or any host that is not
# explicitly local/isolated, is refused.
#
# This is deliberately NOT a production path. Production uses
# scripts/apply_convergence_plan.sh (reviewed set, sha256-pinned,
# --single-transaction, fail-closed).

set -uo pipefail

TARGET=""
DIR="${FIXTURE_MIGRATIONS_DIR:-supabase/migrations}"

while [ $# -gt 0 ]; do
  case "$1" in
    --target) TARGET="${2:-}"; shift 2 ;;
    --dir)    DIR="${2:-}"; shift 2 ;;
    *) echo "ERROR: unknown argument: $1" >&2; exit 2 ;;
  esac
done

if [ -z "$TARGET" ]; then
  echo "ERROR: --target <isolated-db-url> is required." >&2
  exit 2
fi

# --- hard target isolation -------------------------------------------------
# Refuse anything that could be production. Two independent gates:
#   (a) an explicit denylist of production markers
#   (b) an allowlist: the host must be local or explicitly marked isolated
case "$TARGET" in
  *kgsgqvatyleetyquffya*|*supabase.co*|*supabase.com*|*pooler.supabase*)
    echo "ERROR: refusing to run against a Supabase/production host." >&2
    echo "       This utility is for disposable local databases only." >&2
    exit 3 ;;
esac

# Extract the host from either DSN form:
#   URI form      postgresql://user:pw@host:port/db
#   keyword form  postgresql:///db?host=/path/to/socket&port=5432
if case "$TARGET" in *"host="*) true ;; *) false ;; esac; then
  HOSTPART="${TARGET#*host=}"; HOSTPART="${HOSTPART%%&*}"
else
  HOSTPART="${TARGET#*@}"; HOSTPART="${HOSTPART%%/*}"
fi
# Strip any :port suffix so the comparison is host-only.
case "$HOSTPART" in *:*) HOSTPART="${HOSTPART%%:*}" ;; esac

case "$HOSTPART" in
  localhost|127.0.0.1|::1|/*|*isolated*|*fixture*)
    : ;;  # acceptable
  *)
    echo "ERROR: target host '$HOSTPART' is not recognisably local or isolated." >&2
    echo "       Refusing. Use localhost, a unix socket path, or a host containing" >&2
    echo "       'isolated'/'fixture'. This utility must never reach production." >&2
    exit 3 ;;
esac

if ! command -v psql >/dev/null 2>&1; then
  echo "ERROR: psql not found." >&2; exit 2
fi
if [ ! -d "$DIR" ]; then
  echo "ERROR: migrations directory '$DIR' not found." >&2; exit 2
fi

echo "fixture target: $HOSTPART"
echo "migrations dir: $DIR"
applied=0; failed=0
for f in $(ls "$DIR"/*.sql 2>/dev/null | sort); do
  name=$(basename "$f")
  if psql "$TARGET" -v ON_ERROR_STOP=1 -q --single-transaction -f "$f" >/dev/null 2>&1; then
    echo "OK   $name"; applied=$((applied+1))
  else
    echo "FAIL $name" >&2; failed=$((failed+1))
  fi
done

echo "fixture result: $applied applied, $failed failed"
# Fail closed: any failure is a nonzero exit. (The retired script returned 0 here.)
[ "$failed" -eq 0 ] || exit 5
