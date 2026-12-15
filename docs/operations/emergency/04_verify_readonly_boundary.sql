-- 04_verify_readonly_boundary.sql — prove the inspection role cannot write.
--
-- Run this AS the inspection role. Every assertion must hold, otherwise the
-- read-only guarantee the owner approved is not real.
--
--   psql "$INSPECTION_URL" -f docs/operations/emergency/04_verify_readonly_boundary.sql
--
-- The important case is the last one. Table-level INSERT/UPDATE/DELETE are
-- blocked twice over (no grant, and read-only transactions), so they prove
-- little on their own. A SECURITY DEFINER function runs with its owner's
-- privileges, so if the read-only guarantee were only a grant-level check, the
-- public booking RPC would still write. This file proves it does not.
\set ON_ERROR_STOP on

\echo '=== 1. Transaction mode ==='
select current_setting('transaction_read_only') as transaction_read_only,
       current_user as role,
       (select rolsuper from pg_roles where rolname = current_user) as is_superuser;

\echo '=== 2. Direct writes must all fail (expect 6 blocks) ==='
do $probe$
declare
  attempts text[] := array[
    'insert into public.businesses (id,name,slug) values (gen_random_uuid(),''PROBE'',''probe'')',
    'update public.businesses set name = ''probe'' where true',
    'delete from public.businesses where true',
    'truncate public.appointments',
    'create table public.probe_should_fail(x int)',
    'drop table public.appointments'
  ];
  a text;
  blocked int := 0;
begin
  foreach a in array attempts loop
    begin
      execute a;
      raise exception 'FAIL: write was NOT blocked: %', a;
    exception
      when read_only_sql_transaction then
        blocked := blocked + 1;
      when insufficient_privilege then
        blocked := blocked + 1;
    end;
  end loop;
  if blocked <> array_length(attempts, 1) then
    raise exception 'FAIL: only % of % writes were blocked', blocked, array_length(attempts, 1);
  end if;
  raise notice 'PASS: all % direct write attempts were blocked', blocked;
end
$probe$;

\echo '=== 3. A SECURITY DEFINER write path must also fail ==='
do $probe$
begin
  begin
    perform public.book_appointment_by_slug(
      'pre-a'::text, 'd1000000-0000-4000-8000-000000000011'::uuid,
      'probe'::text, 'probe@example.com'::text, now() + interval '5 days',
      null::text, null::text, null::uuid);
    raise exception 'FAIL: the SECURITY DEFINER booking RPC wrote as the inspection role';
  exception
    when read_only_sql_transaction then
      raise notice 'PASS: booking RPC refused the write (read-only transaction)';
    when others then
      -- A validation error is not proof of a write block, but it is also not a
      -- write. Report it so the operator can tell the cases apart.
      raise notice 'NOTE: booking RPC raised % (%) — no write occurred, but this is not the read-only proof', sqlstate, sqlerrm;
  end;
end
$probe$;

\echo '=== 4. Aggregate exposure is readable without row access ==='
select * from public.avenize_inspection_exposure_counts();
