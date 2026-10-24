#!/usr/bin/env bash
# reproduce_convergence_prerequisite_defect.sh
#
# REGRESSION REPRODUCER — not a release gate.
#
# WHAT THIS PROVES, AND WHAT IT DOES NOT
# The blocking governance control for this defect class is the STATIC checker
# `scripts/check_reviewed_set_table_coverage.py`, registered as
# `supabase.reviewed_set.table_coverage`. That checker proves the reviewed set
# CONTAINS the prerequisite. It does not run PostgreSQL.
#
# This script proves the complementary RUNTIME fact: that PostgreSQL actually
# REJECTS the migration when the prerequisite is absent, and ACCEPTS it when the
# prerequisite exists. A static check asserts; it cannot demonstrate the engine's
# behaviour. The two mechanisms establish different things and neither replaces
# the other. This script is deliberately NOT wired as a gate — it is regression
# evidence for one specific failure mode.
#
# THE DEFECT
# The CL-56 plan omitted `zzzb_security_audit_log_bootstrap.sql` while including
# `zzzc_my_security_events.sql`, a `language sql` function whose body reads
# `public.security_audit_log`. Postgres validates a SQL-language body at CREATE
# time (plpgsql bodies resolve names at execution), so the apply aborted.
#
# WHY THE REHEARSAL MISSED IT
# The rehearsal recreates drift by DROPPING the objects the live report names
# missing. That table is never named — it is not a contract object and the
# verifier never probes it — so it never entered the plan and was never dropped.
# The rehearsal base was a full chain that already contained the table. A green
# rehearsal against a fully migrated database therefore did not imply an
# appliable plan.
#
# ISOLATION
# Runs only against a disposable postgres container this script creates and
# removes. It never contacts production, never reads SUPABASE_DB_URL, and never
# applies the convergence plan. No credentials are required or used.
#
# Usage: bash scripts/reproduce_convergence_prerequisite_defect.sh
# Exit:  0 both expected outcomes observed; 1 either missing; 2 environment.

set -uo pipefail

C=avenize-prereq-repro
DB=avenize
# Pinned to the exact patch production reports (17.6), not the floating `17`.
# A floating tag would silently change what this evidence means.
PG_IMAGE=postgres:17.6
PSQL="psql -U postgres -d $DB -q -v ON_ERROR_STOP=1"

if docker info >/dev/null 2>&1; then DOCKER=docker
elif sudo -n docker info >/dev/null 2>&1; then DOCKER="sudo -n docker"
else echo "docker not available (tried plain and sudo -n)"; exit 2; fi

cleanup() { $DOCKER rm -f "$C" >/dev/null 2>&1; }
trap cleanup EXIT

$DOCKER rm -f "$C" >/dev/null 2>&1
$DOCKER run --rm -d --name "$C" -e POSTGRES_PASSWORD=t -e POSTGRES_DB="$DB" "$PG_IMAGE" >/dev/null 2>&1 \
  || { echo "could not start $PG_IMAGE"; exit 2; }

# Wait for readiness and FAIL if it never arrives. The previous version fell
# through the loop silently, so a container that never became ready produced
# confusing downstream errors instead of an environment failure.
ready=0
for _ in $(seq 1 30); do
  if $DOCKER exec "$C" pg_isready -U postgres >/dev/null 2>&1; then ready=1; break; fi
  sleep 1
done
if [ "$ready" -ne 1 ]; then echo "$PG_IMAGE did not become ready within 30s"; exit 2; fi

echo "== 0. version under test =="
$DOCKER exec "$C" postgres --version | sed 's/^/   /'
echo "   (production reports 17.6)"

echo
echo "== 1. the shape from zzzc_my_security_events.sql, on a database WITHOUT security_audit_log =="
out=$($DOCKER exec -i "$C" sh -c "$PSQL" <<'SQL' 2>&1
create function public.my_security_events(p_limit integer default 50)
returns table(id uuid)
language sql security definer set search_path = '' stable
as $$ select e.id from public.security_audit_log e limit 1 $$;
SQL
)
printf '%s\n' "$out" | sed 's/^/   /'

rc=0
if printf '%s' "$out" | grep -q 'relation "public.security_audit_log" does not exist'; then
  echo "   ok   PostgreSQL rejected the migration (expected outcome 1/2)"
else
  echo "   FAIL expected 'relation \"public.security_audit_log\" does not exist'; got the above"
  rc=1
fi

echo
echo "== 2. control: the same function succeeds once the prerequisite exists =="
$DOCKER exec -i "$C" sh -c "$PSQL" >/dev/null 2>&1 <<'SQL'
create table public.security_audit_log(
  id uuid default gen_random_uuid() primary key,
  user_id uuid, event_type text, success boolean,
  created_at timestamptz default now(), metadata jsonb default '{}'::jsonb);
SQL
out2=$($DOCKER exec -i "$C" sh -c "$PSQL" <<'SQL' 2>&1
create function public.my_security_events(p_limit integer default 50)
returns table(id uuid)
language sql security definer set search_path = '' stable
as $$ select e.id from public.security_audit_log e limit 1 $$;
SQL
)
if [ -z "$out2" ]; then
  echo "   ok   PostgreSQL accepted it once the table exists (expected outcome 2/2)"
else
  printf '%s\n' "$out2" | sed 's/^/   /'
  echo "   FAIL the control did not create cleanly"
  rc=1
fi

echo
if [ "$rc" -eq 0 ]; then
  echo "REPRODUCTION COMPLETE: PostgreSQL rejects the migration without the"
  echo "prerequisite and accepts it with it. Static gate:"
  echo "  scripts/check_reviewed_set_table_coverage.py"
  echo "See docs/operations/CL56_RECONCILIATION_REVIEW_PACKET_2026-10-23.md section 1."
else
  echo "REPRODUCTION FAILED: one or both expected outcomes were not observed."
fi
exit "$rc"
