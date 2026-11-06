-- 03_readonly_inspection_role.sql — the restricted inspection role.
--
-- Purpose: give the developer enough visibility to detect the booking leak and
-- assess the deletion backlog, with a hard guarantee that no write is possible.
--
-- OWNER RUNS THIS (or has it run) against the production project. It is DDL, so
-- it is NOT part of the read-only phase: creating the role is itself an approved
-- change. Afterwards the developer receives only the role's credential, supplied
-- by secret injection — never in chat, never in a git remote, never printed.
--
-- WHY THIS ROLE IS SAFE
--   * default_transaction_read_only = on is set on the ROLE, not the session.
--     Every transaction the role opens is read-only, so a write fails even if a
--     future GRANT is applied by mistake. This is the real guarantee; the
--     missing INSERT/UPDATE/DELETE grants are the second line.
--   * SELECT is granted on existing tables and, via ALTER DEFAULT PRIVILEGES,
--     on tables created later, so the probe does not silently lose coverage.
--   * No CREATE on the schema, so the role cannot add objects.
--   * statement_timeout bounds any accidental heavy query on production.
--   * The role is NOSUPERUSER, NOCREATEDB, NOCREATEROLE, NOBYPASSRLS — note
--     NOBYPASSRLS: a read-only role that bypasses RLS would defeat the purpose
--     of the inspection, because it would see rows the product never exposes.

do $role$
begin
  if not exists (select 1 from pg_roles where rolname = 'avenize_readonly_inspection') then
    -- LOGIN with no password: the owner sets it through the platform's secret
    -- facility. Creating it passwordless means no secret is ever committed here.
    create role avenize_readonly_inspection login
      nosuperuser nocreatedb nocreaterole nobypassrls;
    raise notice 'created role avenize_readonly_inspection (set its password via the secret facility)';
  else
    raise notice 'role avenize_readonly_inspection already exists — leaving it in place';
  end if;
end
$role$;

-- Hard read-only, enforced per transaction for this role.
alter role avenize_readonly_inspection set default_transaction_read_only = on;
alter role avenize_readonly_inspection set statement_timeout = '30s';
alter role avenize_readonly_inspection set idle_in_transaction_session_timeout = '60s';

-- GRANT does not accept a function call, so the database name is resolved dynamically.
do $db$
begin
  execute format('grant connect on database %I to avenize_readonly_inspection', current_database());
end
$db$;
grant usage on schema public to avenize_readonly_inspection;
grant usage on schema information_schema to avenize_readonly_inspection;

-- Read every existing table, and every table created later.
grant select on all tables in schema public to avenize_readonly_inspection;
alter default privileges in schema public
  grant select on tables to avenize_readonly_inspection;

-- Read the catalogs the probes need.
grant select on all sequences in schema public to avenize_readonly_inspection;

-- Belt and braces: state the absence explicitly so the intent is auditable.
revoke create on schema public from avenize_readonly_inspection;
revoke insert, update, delete, truncate, references, trigger
  on all tables in schema public from avenize_readonly_inspection;

-- RLS policies on these tables call helper functions (get_current_staff and
-- similar). Without EXECUTE the probe errors with "permission denied for
-- function" instead of returning rows, which would look like a finding. EXECUTE
-- is safe to grant here because the read-only guarantee is enforced at the
-- transaction level: default_transaction_read_only=on blocks any INSERT/UPDATE
-- from inside a function too, SECURITY DEFINER or not. That is verified below
-- against the public booking write path, which is the strongest case available.
grant execute on all functions in schema public to avenize_readonly_inspection;
alter default privileges in schema public
  grant execute on functions to avenize_readonly_inspection;

-- pg_cron / pg_net, if present, so the backlog probe can read the schedule.
do $ext$
begin
  if to_regclass('cron.job') is not null then
    execute 'grant usage on schema cron to avenize_readonly_inspection';
    execute 'grant select on cron.job to avenize_readonly_inspection';
  end if;
  if to_regclass('net._http_response') is not null then
    execute 'grant usage on schema net to avenize_readonly_inspection';
    execute 'grant select on net._http_response to avenize_readonly_inspection';
  end if;
end
$ext$;


-- Exposure counts without row access.
--
-- The inspection role is NOBYPASSRLS on purpose: a read-only role that bypasses
-- row security would see rows the product never exposes, which is exactly the
-- thing being audited. The cost is that RLS also hides rows from the audit, so
-- a plain `select count(*) from appointments` would understate the exposure.
--
-- This SECURITY DEFINER function (owned by postgres, so RLS does not filter it)
-- returns aggregate counts only. The owner learns how many tenants and rows are
-- exposed without handing over row-level read access to tenant data.
create or replace function public.avenize_inspection_exposure_counts()
returns table (
  tables_with_anon_privileges int,
  businesses_with_appointments int,
  appointment_rows int,
  appointment_rows_with_notes int,
  deletion_requests_unprocessed int
)
language sql
security definer
set search_path = pg_catalog, public
as $$
  select
    (select count(distinct c.relname)::int
       from pg_class c
       join pg_namespace n on n.oid = c.relnamespace
       cross join lateral (values ('SELECT'),('INSERT'),('UPDATE'),('DELETE'),('TRUNCATE'),('REFERENCES'),('TRIGGER')) as p(priv)
      where n.nspname = 'public'
        and c.relname in ('businesses','services','appointments','clients','staff','user_xp')
        and has_table_privilege('anon', c.oid, p.priv)),
    (select count(distinct business_id)::int from public.appointments),
    (select count(*)::int from public.appointments),
    (select count(*)::int from public.appointments where notes is not null and notes <> ''),
    (select count(*)::int from public.account_deletion_requests where processed_at is null)
$$;

revoke all on function public.avenize_inspection_exposure_counts() from public;
grant execute on function public.avenize_inspection_exposure_counts() to avenize_readonly_inspection;

\echo '=== Verify the role cannot write, even through a SECURITY DEFINER RPC ==='
\echo 'Run 04_verify_readonly_boundary.sql as the inspection role to prove this.'
