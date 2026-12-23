-- Platform workforce authority — grant-order closure
--
-- WHY THIS FILE EXISTS
--   998_create_all_missing_tables.sql blanket-grants
--       GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES ... TO authenticated
--       GRANT EXECUTE ON ALL FUNCTIONS ... TO authenticated
--   and '9' sorts after '2', so 998 runs AFTER every dated migration. Any
--   REVOKE inside 20261223120000_platform_workforce_authority.sql would be
--   silently undone on a fresh replay.
--
--   Authorization does NOT depend on this file: every gated function checks its
--   scope inside its body, and the five tables are RLS deny-all. This file is
--   defence in depth so the internal writers cannot be called directly to forge
--   or spam the audit trail.
--
-- SORTING
--   The name carries more leading 'z' characters than any other migration, so it
--   is the last file applied. It therefore cannot be undone by a later grant.
--
-- Idempotent: every statement is REVOKE/GRANT and each is guarded so a function
-- or table absent on a given database is skipped instead of aborting the file.

-- ---------------------------------------------------------------------------
-- 1. Internal writers are not client-callable.
--    record_platform_admin_audit resolves the actor from auth.uid(), so a
--    direct caller cannot impersonate someone else — but they could still plant
--    bogus 'success' entries. Refuse the call entirely.
-- ---------------------------------------------------------------------------
do $$
declare
  fn text;
  sig text;
begin
  foreach fn in array array[
    'record_platform_admin_audit',
    'platform_scope_denied',
    'platform_current_employee',
    'platform_admin_audit_immutable'
  ] loop
    for sig in
      select p.oid::regprocedure::text
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname = fn
    loop
      execute format('revoke all on function %s from public, anon, authenticated', sig);
    end loop;
  end loop;
exception when others then
  raise notice 'platform workforce closure: internal writer revoke skipped: %', sqlerrm;
end $$;

-- service_role keeps EXECUTE for seeding/repair work.
do $$
declare
  fn text;
  sig text;
begin
  foreach fn in array array[
    'record_platform_admin_audit',
    'platform_current_employee'
  ] loop
    for sig in
      select p.oid::regprocedure::text
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname = fn
    loop
      execute format('grant execute on function %s to service_role', sig);
    end loop;
  end loop;
exception when others then
  raise notice 'platform workforce closure: service_role grant skipped: %', sqlerrm;
end $$;

-- ---------------------------------------------------------------------------
-- 2. The public platform RPCs: authenticated only, never anon.
-- ---------------------------------------------------------------------------
do $$
declare
  fn text;
  sig text;
begin
  foreach fn in array array[
    'has_platform_scope',
    'platform_scope_catalog',
    'platform_register_employee',
    'platform_activate_employee',
    'platform_suspend_employee',
    'platform_offboard_employee',
    'platform_grant_scope',
    'platform_revoke_scope',
    'platform_workforce_overview',
    'platform_admin_audit_read'
  ] loop
    for sig in
      select p.oid::regprocedure::text
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname = fn
    loop
      execute format('revoke all on function %s from public, anon', sig);
      execute format('grant execute on function %s to authenticated', sig);
    end loop;
  end loop;
exception when others then
  raise notice 'platform workforce closure: RPC grant skipped: %', sqlerrm;
end $$;

-- ---------------------------------------------------------------------------
-- 3. The five tables: no client verb at all. RLS already denies every row; this
--    removes the grant so a future policy mistake cannot expose them.
-- ---------------------------------------------------------------------------
do $$
declare
  t text;
begin
  foreach t in array array[
    'platform_departments',
    'platform_employees',
    'platform_permission_grants',
    'platform_work_assignments',
    'platform_admin_audit'
  ] loop
    if to_regclass('public.' || t) is not null then
      execute format('revoke all on table public.%I from public, anon, authenticated', t);
    end if;
  end loop;
exception when others then
  raise notice 'platform workforce closure: table revoke skipped: %', sqlerrm;
end $$;

-- ---------------------------------------------------------------------------
-- 4. Owner gate stays callable: the console and 43 functions depend on it.
-- ---------------------------------------------------------------------------
do $$
begin
  execute 'revoke all on function public.is_riverways_admin() from public, anon';
  execute 'grant execute on function public.is_riverways_admin() to authenticated';
  execute 'revoke all on function public.is_platform_admin() from public, anon';
  execute 'grant execute on function public.is_platform_admin() to authenticated';
exception when others then
  raise notice 'platform workforce closure: owner gate grant skipped: %', sqlerrm;
end $$;
