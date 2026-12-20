-- =============================================================================
-- Revoke legacy anonymous table access to the public booking tables
-- =============================================================================
-- DEFECT (verified against the migration chain, not inferred):
--
--   076 added `clients_public_update` with `USING (business_id IS NOT NULL)`.
--   Its comment claims the upsert's ON CONFLICT clause provides row-level
--   scoping. That is not how RLS works: USING decides which rows an UPDATE may
--   touch, so any anonymous holder of the publishable key could update ANY
--   client row of ANY tenant, and 043's `clients_public_insert` let them create
--   rows in any tenant. `appointments_public_insert` was equally broad.
--
--   The policies outlived their purpose. 20260822000000_public_booking_rpc.sql
--   moved the booking write path behind `book_appointment_by_slug`
--   (SECURITY DEFINER), and PublicAppointments.tsx now calls that RPC for the
--   write and only SELECTs appointments for availability. Nothing in the app
--   writes clients or appointments anonymously any more.
--
--   On bare postgres these policies are inert (anon holds no table privilege),
--   which is why a CI database does not reproduce the exposure. On hosted
--   Supabase, default privileges grant table verbs to `anon`, so the policies
--   were live in production.
--
-- FIX:
--   Drop the three permissive write policies and revoke anon write privileges.
--   The read path is preserved: anon keeps SELECT on services and appointments
--   (needed by the booking page) and the narrow `appointments_public_select_by_ref`
--   policy still gates which rows are visible.
-- =============================================================================

\set ON_ERROR_STOP on

drop policy if exists clients_public_update   on public.clients;
drop policy if exists clients_public_insert   on public.clients;
drop policy if exists appointments_public_insert on public.appointments;

-- Defence in depth: a policy without a privilege does nothing, but a privilege
-- without a policy becomes an exposure the moment a policy is re-added.
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    execute 'revoke insert, update, delete on public.clients from anon';
    execute 'revoke insert, update, delete on public.appointments from anon';
  end if;
end $$;

-- The write path must remain callable by anonymous bookers.
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    execute 'grant execute on function public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) to anon';
  end if;
exception
  when undefined_function then
    raise notice 'book_appointment_by_slug is absent; skipping its anon grant';
end $$;

comment on table public.clients is
  'Tenant CRM contacts. Anonymous access is read-only for the booking RPC; direct anon INSERT/UPDATE was revoked in 20261220120000.';
