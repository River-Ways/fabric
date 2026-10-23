#!/usr/bin/env bash
# prod_ro_query.sh — production query helper that fails closed on target confusion.
#
# WHY THIS EXISTS (incident 2026-10-22)
# -------------------------------------
# A previous revision of this helper trusted the ambient SUPABASE_DB_URL. During a
# test run that variable had been exported to point at a LOCAL container, and the
# export persisted. Subsequent "production" queries silently ran against the local
# PostgreSQL container, and a CREATE TABLE issued against it succeeded. That write
# was not authorized against production, and the only reason it did not land there
# is that the target was wrong in our favour. Relying on BEGIN READ ONLY did not
# help, because the intent was never to write.
#
# The lesson: the dangerous failure mode is not a malicious statement, it is a
# correct statement sent to the wrong server. So this helper establishes WHO and
# WHERE before it sends anything, and refuses on ambiguity.
#
# LAYERS
#   1. Target identity. The server address must be a public/routable address.
#      RFC1918, loopback, link-local and Docker bridge ranges are REFUSED. This
#      is the check that would have caught the incident.
#   2. Explicit expectation. PROD_EXPECT_PROJECT (or PROD_EXPECT_HOST) must be set
#      and must match; a wrong or absent expectation is a refusal, never a
#      warning. Set them from a file, not from shell history.
#   3. Capability proof. The connected role's DDL/DML privileges are read from
#      the server and reported. An over-privileged role is refused unless
#      ALLOW_PRIVILEGED_ROLE=1 acknowledges that this is a TARGET guard, not a
#      privilege boundary.
#   4. Statement guard. Rejects mutation-shaped SQL AND the read-only-transaction
#      escape hatches: COPY ... TO/FROM PROGRAM, dblink, lo_export/lo_import,
#      pg_write_file, ALTER SYSTEM. A read-only transaction does not stop any of
#      those, so they cannot be allowed through on the strength of it.
#   5. BEGIN READ ONLY, server-enforced, still applied as defence in depth.
#
# Usage:
#   PROD_EXPECT_PROJECT=kgsgqvatyleetyquffya scripts/prod_ro_query.sh "SELECT 1;"
#   PROD_EXPECT_PROJECT=... scripts/prod_ro_query.sh --identity      # check only
#   PROD_EXPECT_PROJECT=... scripts/prod_ro_query.sh --capabilities
#
# Exit codes: 2 bad usage/refused statement, 3 identity/expectation failure,
#             4 over-privileged role without acknowledgement, 5 query failed.
set -uo pipefail

: "${SUPABASE_DB_URL:?SUPABASE_DB_URL must be set}"

MODE="query"
case "${1:-}" in
  --identity) MODE="identity"; shift ;;
  --capabilities) MODE="capabilities"; shift ;;
esac

sql="${1:-}"
[ "$MODE" = "query" ] && [ -z "$sql" ] && sql="$(cat)"

# ---- 4. statement guard -----------------------------------------------------
if [ "$MODE" = "query" ]; then
  if grep -Eqi '^[[:space:]]*(insert|update|delete|drop|create|alter|truncate|grant|revoke|comment|copy|vacuum|reindex|call|do|refresh|cluster|security)[[:space:]]' <<<"$sql"; then
    echo "REFUSED: statement looks like a mutation; this helper is read-only." >&2
    exit 2
  fi
  # A read-only transaction does NOT neutralise these: COPY ... TO PROGRAM runs a
  # shell command, dblink writes to another database, lo_export writes files,
  # ALTER SYSTEM is not transactional.
  if grep -Eqi 'program[[:space:]]|dblink|lo_export|lo_import|pg_write_file|pg_write_binary_file|alter[[:space:]]+system|pg_read_server_files|pg_ls_dir' <<<"$sql"; then
    echo "REFUSED: statement uses a read-only-transaction escape hatch (COPY..PROGRAM/dblink/lo_*/ALTER SYSTEM)." >&2
    exit 2
  fi
fi

PSQL=(psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 -X -q -A -t -P pager=off)

# ---- 1/2/3. identity, expectation and capability, in ONE transaction ---------
# Read in a single session so the identity that is asserted is the identity that
# answers the question. Reconnecting for a second check would reintroduce the
# race this helper exists to close.
IDENT_SQL=$(cat <<'SQL'
SELECT
  current_database(),
  COALESCE(inet_server_addr()::text, 'local-socket'),
  current_user,
  session_user,
  (SELECT setting FROM pg_settings WHERE name = 'server_version'),
  has_database_privilege(current_user, current_database(), 'CREATE'),
  has_schema_privilege(current_user, 'public', 'CREATE'),
  -- has_table_privilege() raises if the relation is absent, which would abort the
  -- whole identity probe on a database that simply lacks the table and hide the
  -- target check behind an unrelated error. Resolve the OID first and coalesce.
  COALESCE((SELECT has_table_privilege(current_user, c.oid, 'INSERT')
              FROM pg_class c WHERE c.oid = to_regclass('public.payments')), false),
  COALESCE((SELECT has_table_privilege(current_user, c.oid, 'UPDATE')
              FROM pg_class c WHERE c.oid = to_regclass('public.payments')), false),
  COALESCE((SELECT has_table_privilege(current_user, c.oid, 'DELETE')
              FROM pg_class c WHERE c.oid = to_regclass('public.payments')), false),
  COALESCE((SELECT has_table_privilege(current_user, c.oid, 'TRUNCATE')
              FROM pg_class c WHERE c.oid = to_regclass('public.payments')), false);
SQL
)
ident=$("${PSQL[@]}" -c "BEGIN READ ONLY;" -c "$IDENT_SQL" -c "ROLLBACK;" 2>&1)
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "ERROR: could not read connection identity (exit $rc). Refusing to continue." >&2
  sed -E 's#(://)[^@]*@#\1***@#g' <<<"$ident" >&2
  exit 3
fi

IFS='|' read -r db srv usr susr ver can_db_create can_schema_create can_ins can_upd can_del can_trunc <<<"$ident"

echo "target: db=$db server=$srv user=$usr session_user=$susr pg=$ver"
echo "role capabilities: CREATE(db)=$can_db_create CREATE(public)=$can_schema_create INSERT=$can_ins UPDATE=$can_upd DELETE=$can_del TRUNCATE=$can_trunc"

# Private / loopback / link-local / docker ranges. 172.16.0.0/12 covers the
# 172.17.0.0/16 docker bridge that the incident ran against.
if [[ "$srv" == local-socket ]]; then
  echo "REFUSED: connected via a local socket, not a network server. Not production." >&2
  exit 3
fi
if [[ "$srv" =~ ^(127\.|10\.|192\.168\.|169\.254\.|::1|fe80:) ]] || \
   [[ "$srv" =~ ^172\.(1[6-9]|2[0-9]|3[01])\. ]]; then
  echo "REFUSED: server address $srv is private/loopback/link-local. This is not a remote production server." >&2
  echo "         (The 2026-10-22 incident ran against 172.17.0.2 — a Docker bridge address.)" >&2
  exit 3
fi

if [ -z "${PROD_EXPECT_PROJECT:-}" ] && [ -z "${PROD_EXPECT_HOST:-}" ]; then
  echo "REFUSED: set PROD_EXPECT_PROJECT (or PROD_EXPECT_HOST). An unstated expectation" >&2
  echo "         cannot be checked, and an unchecked target is how the incident happened." >&2
  exit 3
fi

if [ -n "${PROD_EXPECT_HOST:-}" ]; then
  # Match on the host we were told to expect, resolved, not on the pooler's
  # internal address (which is a load balancer and changes).
  got_host=$(python3 - "$SUPABASE_DB_URL" <<'PY'
import sys, urllib.parse
print((urllib.parse.urlparse(sys.argv[1]).hostname or "").lower())
PY
)
  if [ "$got_host" != "${PROD_EXPECT_HOST,,}" ]; then
    echo "REFUSED: connected host '$got_host' does not match PROD_EXPECT_HOST '$PROD_EXPECT_HOST'." >&2
    exit 3
  fi
fi

# Project-ref assertion. On a Supabase pooler the role is postgres.<ref>, which is
# the one place the ref is visible from inside the connection.
if [ -n "${PROD_EXPECT_PROJECT:-}" ]; then
  ref="${usr#postgres.}"
  if [ "$ref" = "$usr" ]; then
    # Direct (non-pooler) connections do not carry the ref in the role. Require an
    # explicit acknowledgement rather than silently passing.
    if [ "${PROD_REF_UNVERIFIABLE_ACK:-}" != "1" ]; then
      echo "REFUSED: cannot derive the project ref from role '$usr'; set" >&2
      echo "         PROD_REF_UNVERIFIABLE_ACK=1 to proceed on the host check alone." >&2
      exit 3
    fi
    echo "note: project ref not derivable from role; proceeding on host check (acknowledged)"
  elif [ "$ref" != "$PROD_EXPECT_PROJECT" ]; then
    echo "REFUSED: connection is for project '$ref' but PROD_EXPECT_PROJECT is '$PROD_EXPECT_PROJECT'." >&2
    exit 3
  else
    echo "project ref: $ref (matches PROD_EXPECT_PROJECT)"
  fi
fi

if [ "$MODE" = "identity" ]; then exit 0; fi

# ---- 3. capability gate -----------------------------------------------------
if [ "$can_db_create" = "t" ] || [ "$can_schema_create" = "t" ] || [ "$can_ins" = "t" ] || \
   [ "$can_upd" = "t" ] || [ "$can_del" = "t" ] || [ "$can_trunc" = "t" ]; then
  if [ "${ALLOW_PRIVILEGED_ROLE:-}" != "1" ]; then
    echo "REFUSED: role '$usr' can write. This connection is a TARGET guard, not a" >&2
    echo "         privilege boundary. Use a restricted read-only role, or set" >&2
    echo "         ALLOW_PRIVILEGED_ROLE=1 to acknowledge the risk explicitly." >&2
    exit 4
  fi
  echo "WARNING: role '$usr' holds write privileges; proceeding because ALLOW_PRIVILEGED_ROLE=1." >&2
fi

if [ "$MODE" = "capabilities" ]; then exit 0; fi

# ---- 5. the query ----------------------------------------------------------
"${PSQL[@]}" -c "BEGIN READ ONLY;" -c "$sql" -c "ROLLBACK;"
