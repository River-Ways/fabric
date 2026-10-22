-- Verification: public booking tenant isolation closure (CL-48).
-- Run after the migration chain. Uses only psql meta-commands so a failure is
-- loud: every assertion below raises unless the closure holds.
\set ON_ERROR_STOP on

-- ---------------------------------------------------------------------------
-- Seed two tenants. Owner bypasses RLS. Identifiers are spec-scoped (CL48-)
-- so this file cannot collide with another spec that seeds the shared database
-- with the conventional 1111.../2222... fixtures. Re-running the file is safe:
-- the seeded rows are removed first.
-- ---------------------------------------------------------------------------
-- Delete by business so the row step 6 books through the RPC (whose reference
-- this file does not choose) is removed too, then work outward to satisfy the
-- appointments -> services / businesses foreign keys.
delete from public.appointments where business_id in ('c1000000-0000-4000-8000-000000000001','c1000000-0000-4000-8000-000000000002');
delete from public.services where business_id in ('c1000000-0000-4000-8000-000000000001','c1000000-0000-4000-8000-000000000002');
delete from public.staff where business_id in ('c1000000-0000-4000-8000-000000000001','c1000000-0000-4000-8000-000000000002');
delete from public.businesses where id in ('c1000000-0000-4000-8000-000000000001','c1000000-0000-4000-8000-000000000002');

insert into public.businesses (id, name, slug) values
 ('c1000000-0000-4000-8000-000000000001','CL48 Tenant A','cl48-tenant-a'),
 ('c1000000-0000-4000-8000-000000000002','CL48 Tenant B','cl48-tenant-b');
insert into public.services (id, business_id, name, price, is_active) values
 ('c1000000-0000-4000-8000-000000000011','c1000000-0000-4000-8000-000000000001','CL48 A Consult',5000,true),
 ('c1000000-0000-4000-8000-000000000012','c1000000-0000-4000-8000-000000000002','CL48 B Secret Service',99999,true);
insert into public.appointments (business_id, service_id, start_time, end_time, booking_reference, status, notes) values
 ('c1000000-0000-4000-8000-000000000001','c1000000-0000-4000-8000-000000000011', now(), now()+interval '1h','CL48-REF-A','confirmed','tenant A private note'),
 ('c1000000-0000-4000-8000-000000000002','c1000000-0000-4000-8000-000000000012', now(), now()+interval '1h','CL48-REF-B','confirmed','tenant B private note');

-- ---------------------------------------------------------------------------
-- 1. Negative controls: anon must hold NO table privilege on the booking surface.
-- ---------------------------------------------------------------------------
do $do$
declare
  v_offender text;
begin
  select string_agg(distinct c.relname || ':' || p.priv, ', ')
    into v_offender
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
  cross join lateral (values ('SELECT'),('INSERT'),('UPDATE'),('DELETE'),('TRUNCATE'),('REFERENCES'),('TRIGGER')) as p(priv)
  where n.nspname = 'public'
    and c.relname in ('businesses','services','appointments','clients','staff','user_xp')
    and has_table_privilege('anon', c.oid, p.priv);
  if v_offender is not null then
    raise exception 'FAIL: anon still holds privileges: %', v_offender;
  end if;
  raise notice 'PASS: anon holds no table privilege on the booking surface';
end
$do$;

-- 2. Negative control: anon cannot read another tenant's rows directly.
do $do$
begin
  begin
    set local role anon;
    perform count(*) from public.services;
    reset role;
    raise exception 'FAIL: anon read public.services directly';
  exception when insufficient_privilege then
    reset role;
    raise notice 'PASS: anon direct read of services denied';
  end;
end
$do$;

-- 3. Negative control: the cross-tenant predicates are gone.
do $do$
declare
  v_found text;
begin
  select string_agg(p.polname, ', ') into v_found
  from pg_policy p join pg_class c on c.oid = p.polrelid
  join pg_namespace n on n.oid = c.relnamespace
  where n.nspname='public'
    and p.polname in ('services_business_select','appointments_public_select_by_ref',
                      'appointments_public_insert','clients_public_insert','clients_public_update');
  if v_found is not null then
    raise exception 'FAIL: cross-tenant policies still present: %', v_found;
  end if;
  raise notice 'PASS: cross-tenant public policies retired';
end
$do$;

-- 4. Positive control: the RPC is callable by anon and returns ONLY the named tenant.
do $do$
declare
  v jsonb;
  v_services jsonb;
begin
  set local role anon;
  v := public.get_public_booking_context('cl48-tenant-a');
  reset role;

  if v is null then
    raise exception 'FAIL: RPC returned null for a valid slug';
  end if;
  if (v->'business'->>'name') <> 'CL48 Tenant A' then
    raise exception 'FAIL: wrong business returned: %', v->'business'->>'name';
  end if;

  v_services := v->'services';
  if jsonb_array_length(v_services) <> 1 then
    raise exception 'FAIL: expected 1 service for cl48-tenant-a, got %', jsonb_array_length(v_services);
  end if;
  if (v_services->0->>'name') <> 'CL48 A Consult' then
    raise exception 'FAIL: wrong service returned: %', v_services->0->>'name';
  end if;
  -- Tenant B's service must NOT appear.
  if v_services::text like '%CL48 B Secret Service%' then
    raise exception 'FAIL: cross-tenant service leaked through the RPC';
  end if;
  raise notice 'PASS: get_public_booking_context returns only the named tenant''s services';
end
$do$;

-- 5. Positive control: availability is scoped to the business and the window.
--    The RPC returns occupancy only (start/end/staff/status) — deliberately no
--    business id, client identity or notes. Isolation is therefore asserted by
--    row count: both tenants have one appointment inside this window, so a
--    cross-tenant leak would return two rows.
do $do$
declare
  v_rows int;
  v_a_start timestamptz;
  v_a_end timestamptz;
begin
  select count(*), min(start_time), max(end_time)
    into v_rows, v_a_start, v_a_end
  from public.get_public_booking_availability('cl48-tenant-a', now()-interval '1d', now()+interval '1d');

  if v_rows <> 1 then
    raise exception 'FAIL: expected 1 appointment for cl48-tenant-a in window, got % (a leak would show 2)', v_rows;
  end if;

  -- And the row returned is tenant A's, not tenant B's.
  if not exists (
    select 1 from public.appointments
    where business_id = 'c1000000-0000-4000-8000-000000000001'
      and start_time = v_a_start and end_time = v_a_end
  ) then
    raise exception 'FAIL: availability returned a row that is not tenant A''s appointment';
  end if;

  -- The window cap must reject an unbounded scan.
  begin
    perform * from public.get_public_booking_availability('cl48-tenant-a', now()-interval '10 years', now()+interval '10 years');
    raise exception 'FAIL: availability accepted an over-wide window';
  exception when others then
    if sqlerrm like 'FAIL:%' then raise; end if;
    raise notice 'PASS: availability rejects an over-wide window';
  end;

  raise notice 'PASS: availability scoped to the named business';
end
$do$;

-- 6. The public write path must still work anonymously, end to end.
do $do$
declare
  v_ref text;
  v_appt uuid;
  v_business uuid;
begin
  set local role anon;
  select booking_reference, appointment_id into v_ref, v_appt
  from public.book_appointment_by_slug(
    'cl48-tenant-a',
    'c1000000-0000-4000-8000-000000000011',
    'Public Booker',
    'booker@example.com',
    now() + interval '3 days'
  );
  reset role;

  if v_ref is null then
    raise exception 'FAIL: public booking returned no reference';
  end if;

  -- Owner read: confirm the booking landed on the tenant that owns the slug.
  select business_id into v_business from public.appointments where id = v_appt;
  if v_business <> 'c1000000-0000-4000-8000-000000000001' then
    raise exception 'FAIL: booking landed on the wrong tenant: %', v_business;
  end if;
  raise notice 'PASS: anonymous booking wrote through the SECURITY DEFINER RPC';
end
$do$;

-- 7. A member of tenant A must still read tenant A's services (RLS intact).
--    Counts only this spec's own service, so another spec's fixtures cannot
--    change the expected value.
do $do$
declare
  v_user uuid := 'c1000000-0000-4000-8000-0000000000a1';
  v_count int;
  v_leaked int;
begin
  insert into auth.users (id, email) values (v_user, 'cl48-owner-a@example.com')
  on conflict (id) do nothing;
  insert into public.staff (business_id, user_id, name, email, role)
  values ('c1000000-0000-4000-8000-000000000001', v_user, 'CL48 Owner A', 'cl48-owner-a@example.com', 'owner')
  on conflict do nothing;

  perform set_config('request.jwt.claims', json_build_object('sub', v_user)::text, true);
  set local role authenticated;
  select count(*) filter (where id = 'c1000000-0000-4000-8000-000000000011'),
         count(*) filter (where business_id <> 'c1000000-0000-4000-8000-000000000001')
    into v_count, v_leaked
  from public.services;
  reset role;
  reset "request.jwt.claims";

  if v_count <> 1 then
    raise exception 'FAIL: tenant A member could not read their own service (RLS regression)';
  end if;
  if v_leaked <> 0 then
    raise exception 'FAIL: tenant A member read % services from another tenant', v_leaked;
  end if;
  raise notice 'PASS: authenticated member reads their own tenant''s services and no others';
end
$do$;

select 'ALL PUBLIC BOOKING TENANT ISOLATION CHECKS PASSED' as result;
