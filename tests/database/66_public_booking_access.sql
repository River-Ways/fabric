-- Regression test: anonymous callers must not write the booking tables directly,
-- and the public booking RPC must remain callable without a session.
--
-- Run against a migrated database. Fails closed: any permissive anon write
-- policy or leftover anon write privilege exits non-zero.

\set ON_ERROR_STOP on
\pset pager off

do $$
declare
  v_bad text;
  v_can boolean;
begin
  -- 1. The permissive write policies must be gone.
  select string_agg(policyname, ', ') into v_bad
  from pg_policies
  where schemaname = 'public'
    and tablename in ('clients', 'appointments')
    and policyname in ('clients_public_update', 'clients_public_insert', 'appointments_public_insert');
  if v_bad is not null then
    raise exception 'permissive anonymous write policies still present: %', v_bad;
  end if;

  -- 2. No anon write privilege may remain on either table.
  select string_agg(table_name || '.' || privilege_type, ', ') into v_bad
  from information_schema.role_table_grants
  where grantee = 'anon'
    and table_name in ('clients', 'appointments')
    and privilege_type in ('INSERT', 'UPDATE', 'DELETE');
  if v_bad is not null then
    raise exception 'anonymous write privileges still granted: %', v_bad;
  end if;

  -- 3. The booking write path must stay reachable without a session.
  if exists (select 1 from pg_roles where rolname = 'anon') then
    v_can := has_function_privilege(
      'anon',
      'public.book_appointment_by_slug(text,uuid,text,text,timestamptz,text,text,uuid)',
      'execute');
    if not v_can then
      raise exception 'anonymous bookers can no longer execute book_appointment_by_slug';
    end if;
  end if;

  -- 4. The narrow read policy for a returning booker must survive.
  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'appointments'
      and policyname = 'appointments_public_select_by_ref'
  ) then
    raise exception 'appointments_public_select_by_ref was removed; returning bookers lose their confirmation view';
  end if;

  raise notice 'ALL CHECKS PASSED: no anonymous write access; booking RPC still callable';
end $$;
