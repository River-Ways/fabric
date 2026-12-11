import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

describe('public appointment access boundary', () => {
  const page = readFileSync('src/pages/PublicAppointments.tsx', 'utf8')
  const migration = readFileSync(
    'supabase/migrations/20261203190000_public_booking_rpc_read_boundary.sql',
    'utf8',
  )
  const availabilityMigration = readFileSync(
    'supabase/migrations/20261211000000_public_booking_availability_rpc.sql',
    'utf8',
  )

  it('requires a published slug and scopes the active service catalogue to that business', () => {
    expect(page).toContain('if (!slug)')
    expect(page).toContain(".select('id, name, slug, timezone')")
    expect(page).toContain(".select('id, business_id, name, description, duration_minutes, price, color, is_active')")
    expect(page).toContain(".eq('business_id', resolvedBusiness.id)")
    expect(page).toContain(".eq('is_active', true)")
    expect(page).not.toContain(".from('staff')")
    expect(page).not.toContain(".select('*')")
  })

  it('uses a business-local day and a scoped RPC instead of exposing appointment rows', () => {
    expect(page).toContain('formatLocalBookingDate(selectedDate)')
    expect(page).toContain('getBusinessDayBounds(selectedDate, business?.timezone)')
    expect(page).toContain("supabase.rpc(")
    expect(page).toContain("'get_public_booking_availability'")
    expect(page).toContain('p_business_slug: business.slug')
    expect(page).toContain('p_day_start: dayStart.toISOString()')
    expect(page).toContain('p_day_end: dayEnd.toISOString()')
    expect(page).not.toContain(".from('appointments')")
    expect(page).not.toContain(".select('start_time, end_time, staff_id, status')")
    expect(page).not.toContain(".select('booking_reference")
    expect(page).not.toContain('client_id')
    expect(page).not.toContain(".select('*')")
    expect(page).toContain('error: availabilityError')
  })

  it('limits anonymous catalogue rows to published businesses and active services', () => {
    expect(migration).toContain('CREATE POLICY public_booking_catalog_read ON public.businesses')
    expect(migration).toContain('CREATE POLICY public_booking_services_read ON public.services')
    expect(migration).toContain('DROP POLICY IF EXISTS "services_business_select" ON public.services')
    expect(migration).toContain('CREATE POLICY services_business_member_select ON public.services')
    expect(migration).toContain('FOR SELECT TO authenticated')
    expect(migration).toContain("status IN ('confirmed', 'pending')")
    expect(migration).toContain('b.slug IS NOT NULL')
  })

  it('closes direct anonymous appointment reads and exposes only busy intervals through a scoped RPC', () => {
    expect(availabilityMigration).toContain('DROP POLICY IF EXISTS public_booking_availability_read ON public.appointments')
    expect(availabilityMigration).toContain('REVOKE SELECT ON TABLE public.appointments FROM PUBLIC, anon')
    expect(availabilityMigration).toContain('REVOKE SELECT (business_id, start_time, end_time, staff_id, status)')
    expect(availabilityMigration).toContain('GRANT EXECUTE ON FUNCTION public.get_public_booking_availability')
    expect(availabilityMigration).toContain('CREATE OR REPLACE FUNCTION private.get_public_booking_availability_impl')
    expect(availabilityMigration).toContain('GRANT USAGE ON SCHEMA private TO anon, authenticated')
    expect(availabilityMigration).toContain('ALTER DEFAULT PRIVILEGES IN SCHEMA private REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC')
    expect(availabilityMigration).toContain('REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA private FROM PUBLIC, anon, authenticated')
    expect(availabilityMigration).toContain('GRANT EXECUTE ON FUNCTION private.can_access_business(UUID) TO authenticated')
    expect(availabilityMigration).toContain('REVOKE ALL ON FUNCTION private.get_public_booking_availability_impl')
    expect(availabilityMigration).toContain('GRANT EXECUTE ON FUNCTION private.get_public_booking_availability_impl')
    expect(availabilityMigration).toContain('SECURITY DEFINER')
    expect(availabilityMigration).toContain('SET search_path = pg_catalog, public, pg_temp')
    const publicRpc = availabilityMigration.split('CREATE OR REPLACE FUNCTION public.get_public_booking_availability')[1]
    expect(publicRpc).toContain('SECURITY INVOKER')
    expect(publicRpc).not.toContain('SECURITY DEFINER')
    expect(availabilityMigration).toContain('b.slug = btrim(p_business_slug)')
    expect(availabilityMigration).toContain('a.business_id = v_business_id')
    expect(availabilityMigration).toContain('RETURNS TABLE (start_time TIMESTAMPTZ, end_time TIMESTAMPTZ)')
    expect(availabilityMigration).toContain("p_day_end - p_day_start < interval '22 hours'")
    expect(availabilityMigration).toContain("p_day_end - p_day_start > interval '26 hours'")
    expect(availabilityMigration).not.toMatch(/GRANT\s+SELECT[\s\S]{0,180}ON TABLE public\.appointments TO anon/i)
  })

  it('removes legacy public writes and appointment-reference reads', () => {
    expect(migration).toContain('DROP POLICY IF EXISTS "clients_public_insert"')
    expect(migration).toContain('DROP POLICY IF EXISTS "clients_public_update"')
    expect(migration).toContain('DROP POLICY IF EXISTS "appointments_public_insert"')
    expect(migration).toContain('DROP POLICY IF EXISTS "appointments_public_select_by_ref"')
  })

  it('repairs the clients.name contract and keeps booking writes atomic', () => {
    expect(migration).toContain('ALTER TABLE public.clients ADD COLUMN IF NOT EXISTS name TEXT')
    expect(migration).toContain('INSERT INTO public.clients (business_id, name, email, phone)')
    expect(migration).not.toContain('clients.business_name')
    expect(migration).toContain('st.business_id = v_business_id')
    expect(migration).toContain('pg_advisory_xact_lock')
    expect(migration).toContain('p_start_time <= now()')
    expect(migration).toContain('REVOKE ALL ON FUNCTION public.book_appointment_by_slug')
    expect(migration).toContain('FROM PUBLIC, anon, authenticated')
    expect(migration).toContain('SET search_path = pg_catalog, public, extensions, pg_temp')
  })
})
