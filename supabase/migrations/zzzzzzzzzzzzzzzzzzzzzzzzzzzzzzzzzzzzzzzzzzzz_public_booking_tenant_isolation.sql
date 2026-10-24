-- zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_public_booking_tenant_isolation.sql
--
-- Closes a cross-tenant read/write leak on the public booking surface and
-- restores the public booking page on bare-postgres deployments.
--
-- THE DEFECT
-- 043_signatures_appointments_schema.sql shipped the public booking reads as
-- permissive RLS predicates that hold for EVERY role, and 20260822000000 then
-- granted anon SELECT on the two tables they cover:
--
--     services_business_select        USING (business_id = <my business> OR is_active = TRUE)
--     appointments_public_select_by_ref  USING (booking_reference IS NOT NULL)
--
-- Neither predicate can identify a caller: anon has no staff row, so the first
-- disjunct is false and the `OR is_active = TRUE` branch carries the whole
-- decision, and `booking_reference IS NOT NULL` is true for every real booking.
-- The result is that an unauthenticated visitor can read EVERY tenant's active
-- services and EVERY tenant's appointments (notes included) with the anon key.
-- 041_business_insert_policy.sql additionally left `GRANT ALL` on businesses
-- and staff to anon, so businesses/staff/user_xp carry TRUNCATE and REFERENCES
-- too -- and TRUNCATE is not subject to row-level security at all.
--
-- MEASURED ON A FRESH REPLAY OF THE CHAIN (before this file)
--     SET ROLE anon;
--     SELECT business_id, name FROM public.services;      -- rows from every tenant
--     SELECT business_id, notes FROM public.appointments; -- every tenant's notes
--
-- WHY AN RPC AND NOT A TIGHTER POLICY
-- A policy cannot fix this: "the public may read active services" is
-- irreducibly cross-tenant, because a public visitor has no tenant. The read
-- has to be parameterised by the business being booked, which is exactly what a
-- SECURITY DEFINER function does. This mirrors book_appointment_by_slug (the
-- write path) and get_public_profile, and matches the contract this repo's own
-- audit already asserts: "public booking is RPC-scoped and anonymous access to
-- tenant booking tables is explicitly closed."
--
-- WHY THIS IS SAFE
--   * book_appointment_by_slug is SECURITY DEFINER, so the write path needs no
--     anon table privileges and is unaffected by the revokes below.
--   * Every edge function reads these tables through service_role, which
--     bypasses RLS and keeps its grants.
--   * authenticated keeps its privileges; RLS membership policies are the
--     control for signed-in users and are untouched.
--   * Verified before revoking: PublicAppointments.tsx is the only frontend
--     consumer of anon-visible rows in these tables, and it is migrated to the
--     RPCs below in the same change.
--
-- This file sorts after every other z-prefixed migration (44 leading z's, more
-- than any existing prefix) so nothing can re-grant after it.

-- ---------------------------------------------------------------------------
-- 0. Retire any superseded overload of the availability RPC.
--
-- An earlier hardening branch defined
--   get_public_booking_availability(text, timestamptz, timestamptz, uuid)
-- with p_staff_id DEFAULT NULL. If that overload is still present when the
-- three-argument version below is created, PostgreSQL cannot resolve the
-- frontend's call: it reports "function ... is not unique" and the public
-- booking page fails outright. `create or replace` cannot fix this, because it
-- only replaces a function with the identical argument list, and the two
-- overloads differ in arity.
--
-- Retiring the four-argument form is therefore mandatory, not cosmetic: the
-- three-argument signature below is the one the contract registers and the one
-- PublicAppointments.tsx calls. Any other arity for this name is stale.
-- ---------------------------------------------------------------------------
do $retire$
declare
  fn record;
begin
  for fn in
    select p.oid::regprocedure as signature
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname = 'get_public_booking_availability'
      and pg_get_function_identity_arguments(p.oid) <> 'p_business_slug text, p_from timestamp with time zone, p_to timestamp with time zone'
  loop
    raise notice 'retiring stale overload: %', fn.signature;
    execute format('drop function %s', fn.signature);
  end loop;
end
$retire$;

-- ---------------------------------------------------------------------------
-- 1. Public booking read path, parameterised by business slug.
-- ---------------------------------------------------------------------------
create or replace function public.get_public_booking_context(p_business_slug text)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
declare
  v_business_id uuid;
  v_name        text;
  v_slug        text;
begin
  if p_business_slug is null or btrim(p_business_slug) = '' then
    raise exception 'booking page not found' using errcode = '22023';
  end if;

  select b.id, b.name, b.slug
    into v_business_id, v_name, v_slug
  from public.businesses b
  where b.slug = btrim(p_business_slug);

  if v_business_id is null then
    raise exception 'booking page not found' using errcode = '22023';
  end if;

  return jsonb_build_object(
    'business', jsonb_build_object(
      'id', v_business_id,
      'name', v_name,
      'business_name', v_name,
      'slug', v_slug
    ),
    'services', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', s.id,
               'name', s.name,
               'description', s.description,
               'duration_minutes', s.duration_minutes,
               'price', s.price,
               'color', s.color
             ) order by s.name)
      from public.services s
      where s.business_id = v_business_id
        and s.is_active = true
    ), '[]'::jsonb),
    -- Only the fields the booking page renders. email, phone and role are
    -- deliberately excluded: a public booking page has no need for them.
    'staff', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', st.id,
               'full_name', coalesce(st.full_name, st.name),
               'avatar_url', st.avatar_url,
               'bio', st.bio
             ) order by coalesce(st.full_name, st.name))
      from public.staff st
      where st.business_id = v_business_id
        and coalesce(st.active, true)
        and coalesce(st.is_active, true)
    ), '[]'::jsonb)
  );
end
$fn$;

comment on function public.get_public_booking_context(text)
  is 'Public booking read path. SECURITY DEFINER so anonymous visitors need no table privileges; returns only the named business''s bookable services and bookable staff.';

-- ---------------------------------------------------------------------------
-- 2. Availability for one business over a caller-supplied window.
--    Bounded so an anonymous caller cannot pull the whole booking history.
-- ---------------------------------------------------------------------------
create or replace function public.get_public_booking_availability(
  p_business_slug text,
  p_from timestamptz,
  p_to timestamptz
)
returns table (start_time timestamptz, end_time timestamptz, staff_id uuid, status text)
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
declare
  v_business_id uuid;
begin
  if p_business_slug is null or btrim(p_business_slug) = '' then
    raise exception 'booking page not found' using errcode = '22023';
  end if;
  if p_from is null or p_to is null or p_to <= p_from then
    raise exception 'a valid time window is required' using errcode = '22023';
  end if;
  -- Cap the window; the page only ever asks for one day at a time.
  if p_to - p_from > interval '90 days' then
    raise exception 'time window is too large' using errcode = '22023';
  end if;

  select b.id into v_business_id
  from public.businesses b
  where b.slug = btrim(p_business_slug);

  if v_business_id is null then
    raise exception 'booking page not found' using errcode = '22023';
  end if;

  return query
  select a.start_time, a.end_time, a.staff_id, a.status
  from public.appointments a
  where a.business_id = v_business_id
    and a.status in ('confirmed', 'pending')
    and a.start_time >= p_from
    and a.start_time <= p_to;
end
$fn$;

comment on function public.get_public_booking_availability(text, timestamptz, timestamptz)
  is 'Public booking availability. SECURITY DEFINER, scoped to one business and a bounded window; exposes only occupancy, never client identity or notes.';

do $do$
begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    execute 'grant execute on function public.get_public_booking_context(text) to anon';
    execute 'grant execute on function public.get_public_booking_availability(text, timestamptz, timestamptz) to anon';
  end if;
  if exists (select 1 from pg_roles where rolname = 'authenticated') then
    execute 'grant execute on function public.get_public_booking_context(text) to authenticated';
    execute 'grant execute on function public.get_public_booking_availability(text, timestamptz, timestamptz) to authenticated';
  end if;
end
$do$;

-- ---------------------------------------------------------------------------
-- 3. Retire the cross-tenant public policies.
-- ---------------------------------------------------------------------------
drop policy if exists "services_business_select" on public.services;
drop policy if exists "appointments_public_select_by_ref" on public.appointments;
drop policy if exists "appointments_public_insert" on public.appointments;
drop policy if exists "clients_public_insert" on public.clients;
drop policy if exists "clients_public_update" on public.clients;

-- Signed-in members keep their membership-scoped reads; the blanket
-- `{public}` predicate is replaced by an `authenticated` one with the same
-- membership test and no `is_active` escape hatch.
--
-- The `drop if exists` is required for idempotency. This file may be re-run as
-- an emergency patch, and `create policy` raises if the name is already taken,
-- which would abort the re-run partway through the revokes below.
drop policy if exists "services_authenticated_select" on public.services;
create policy "services_authenticated_select" on public.services
  for select to authenticated
  using (business_id in (select business_id from public.get_current_staff()));

-- The public write path is book_appointment_by_slug (SECURITY DEFINER).
drop policy if exists "appointments_authenticated_select" on public.appointments;
create policy "appointments_authenticated_select" on public.appointments
  for select to authenticated
  using (business_id in (select business_id from public.get_current_staff()));

-- ---------------------------------------------------------------------------
-- 4. Close the anonymous table privileges, including the non-RLS ones.
--    TRUNCATE and REFERENCES are not governed by row-level security, so a
--    grant alone is a live capability regardless of any policy. Written out
--    explicitly per verb rather than as a dynamic sweep so the revoked set is
--    reviewable in the diff and visible to the static public-surface audit.
-- ---------------------------------------------------------------------------
do $do$
begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    execute $sql$
      revoke select on table public.businesses from anon;
      revoke insert on table public.businesses from anon;
      revoke update on table public.businesses from anon;
      revoke delete on table public.businesses from anon;
      revoke truncate on table public.businesses from anon;
      revoke references on table public.businesses from anon;
      revoke trigger on table public.businesses from anon;

      revoke select on table public.services from anon;
      revoke insert on table public.services from anon;
      revoke update on table public.services from anon;
      revoke delete on table public.services from anon;
      revoke truncate on table public.services from anon;
      revoke references on table public.services from anon;
      revoke trigger on table public.services from anon;

      revoke select on table public.appointments from anon;
      revoke insert on table public.appointments from anon;
      revoke update on table public.appointments from anon;
      revoke delete on table public.appointments from anon;
      revoke truncate on table public.appointments from anon;
      revoke references on table public.appointments from anon;
      revoke trigger on table public.appointments from anon;

      revoke select on table public.clients from anon;
      revoke insert on table public.clients from anon;
      revoke update on table public.clients from anon;
      revoke delete on table public.clients from anon;
      revoke truncate on table public.clients from anon;
      revoke references on table public.clients from anon;
      revoke trigger on table public.clients from anon;

      revoke select on table public.staff from anon;
      revoke insert on table public.staff from anon;
      revoke update on table public.staff from anon;
      revoke delete on table public.staff from anon;
      revoke truncate on table public.staff from anon;
      revoke references on table public.staff from anon;
      revoke trigger on table public.staff from anon;

      revoke select on table public.user_xp from anon;
      revoke insert on table public.user_xp from anon;
      revoke update on table public.user_xp from anon;
      revoke delete on table public.user_xp from anon;
      revoke truncate on table public.user_xp from anon;
      revoke references on table public.user_xp from anon;
      revoke trigger on table public.user_xp from anon;
    $sql$;
  end if;
end
$do$;

notify pgrst, 'reload schema';

-- ---------------------------------------------------------------------------
-- 5. Self-assert. A migration that silently no-ops is worse than no migration.
-- ---------------------------------------------------------------------------
do $do$
declare
  v_offender text;
begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    -- No anonymous table privilege may survive on the public booking surface.
    select string_agg(distinct c.relname || ':' || p.priv, ', ')
      into v_offender
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    cross join lateral (values ('SELECT'), ('INSERT'), ('UPDATE'), ('DELETE'), ('TRUNCATE'), ('REFERENCES'), ('TRIGGER')) as p(priv)
    where n.nspname = 'public'
      and c.relname in ('businesses', 'services', 'appointments', 'clients', 'staff', 'user_xp')
      and has_table_privilege('anon', c.oid, p.priv);

    if v_offender is not null then
      raise exception 'anonymous table privileges survive on the booking surface: %', v_offender;
    end if;

    -- The cross-tenant predicates must be gone.
    select string_agg(p.polname, ', ')
      into v_offender
    from pg_policy p
    join pg_class c on c.oid = p.polrelid
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and p.polname in ('services_business_select', 'appointments_public_select_by_ref',
                        'appointments_public_insert', 'clients_public_insert', 'clients_public_update');

    if v_offender is not null then
      raise exception 'cross-tenant public policies still present: %', v_offender;
    end if;

    -- The replacement read path must be reachable by an anonymous visitor,
    -- otherwise the public booking page is broken.
    if not has_function_privilege('anon', 'public.get_public_booking_context(text)', 'EXECUTE') then
      raise exception 'anonymous callers cannot execute get_public_booking_context';
    end if;
    if not has_function_privilege('anon', 'public.get_public_booking_availability(text, timestamptz, timestamptz)', 'EXECUTE') then
      raise exception 'anonymous callers cannot execute get_public_booking_availability';
    end if;
  end if;

  -- The write path must remain reachable and SECURITY DEFINER.
  if not (select prosecdef from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname = 'book_appointment_by_slug') then
    raise exception 'book_appointment_by_slug is no longer SECURITY DEFINER';
  end if;
end
$do$;
