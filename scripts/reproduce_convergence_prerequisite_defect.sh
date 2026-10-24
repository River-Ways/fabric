#!/usr/bin/env bash
# reproduce_convergence_prerequisite_defect.sh
#
# WHY THIS EXISTS
# The CL-56 plan omitted `zzzb_security_audit_log_bootstrap.sql` while including
# `zzzc_my_security_events.sql`, which is a `language sql` function whose body
# reads `public.security_audit_log`. Postgres validates a SQL-language function
# body at CREATE time, so applying that set to a database without the table
# aborts. This script reproduces the failure on demand so the finding is
# re-runnable evidence rather than a transcribed error message.
#
# It is a MINIMAL reproduction: it creates the exact function shape and shows the
# error. It does not apply the convergence plan and does not touch production.
#
# Usage: bash scripts/reproduce_convergence_prerequisite_defect.sh
# Requires: docker (postgres:17 — production reports 17.6; the earlier
# rehearsal used 15, which is not production-equivalent).

set -uo pipefail

C=avenize-prereq-repro
DB=avenize
PSQL="psql -U postgres -d $DB -q -v ON_ERROR_STOP=1"

# Resolve a working docker invocation: plain, then sudo -n. Some CI containers
# need the daemon reached through sudo; without this the script fails with a
# confusing "could not start postgres:17" instead of saying why.
if docker info >/dev/null 2>&1; then DOCKER=docker
elif sudo -n docker info >/dev/null 2>&1; then DOCKER="sudo -n docker"
else echo "docker not available (tried plain and sudo -n)"; exit 2; fi

cleanup() { $DOCKER rm -f "$C" >/dev/null 2>&1; }
trap cleanup EXIT

$DOCKER rm -f "$C" >/dev/null 2>&1
$DOCKER run --rm -d --name "$C" -e POSTGRES_PASSWORD=t -e POSTGRES_DB="$DB" postgres:17 >/dev/null 2>&1 \
  || { echo "could not start postgres:17"; exit 2; }
for _ in $(seq 1 30); do $DOCKER exec "$C" pg_isready -U postgres >/dev/null 2>&1 && break; sleep 1; done

echo "== 1. the shape from zzzc_my_security_events.sql, on a database WITHOUT security_audit_log =="
out=$($DOCKER exec -i "$C" sh -c "$PSQL" <<'SQL' 2>&1
create function public.my_security_events(p_limit integer default 50)
returns table(id uuid)
language sql security definer set search_path = '' stable
as $$ select e.id from public.security_audit_log e limit 1 $$;
SQL
)
printf '%s\n' "$out" | sed 's/^/   /'

if printf '%s' "$out" | grep -q 'relation "public.security_audit_log" does not exist'; then
  echo
  echo "   CONFIRMED: the migration aborts on a target lacking the table."
else
  echo
  echo "   UNEXPECTED: the expected error did not occur — re-check the shape."
  exit 1
fi

echo
echo "== 2. control: the same function succeeds once the prerequisite exists =="
$DOCKER exec -i "$C" sh -c "$PSQL" >/dev/null 2>&1 <<'SQL'
create table public.security_audit_log(id uuid default gen_random_uuid() primary key, user_id uuid, event_type text, success boolean, created_at timestamptz default now(), metadata jsonb default '{}'::jsonb);
SQL
out2=$($DOCKER exec -i "$C" sh -c "$PSQL" <<'SQL' 2>&1
create function public.my_security_events(p_limit integer default 50)
returns table(id uuid)
language sql security definer set search_path = '' stable
as $$ select e.id from public.security_audit_log e limit 1 $$;
SQL
)
if [ -z "$out2" ]; then
  echo "   ok   the function creates once the table exists (defect is prerequisite-only)"
else
  printf '%s\n' "$out2" | sed 's/^/   /'
  echo "   UNEXPECTED: control failed"
  exit 1
fi

echo
echo "REPRODUCTION COMPLETE: the plan's reader requires a table the plan does not create."
echo "See docs/operations/CL56_RECONCILIATION_REVIEW_PACKET_2026-10-23.md section 1."
