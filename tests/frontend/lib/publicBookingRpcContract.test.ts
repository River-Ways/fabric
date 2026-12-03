import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

describe('public appointment access boundary', () => {
  const page = readFileSync('src/pages/PublicAppointments.tsx', 'utf8')
  const migration = readFileSync(
    'supabase/migrations/20261203190000_public_booking_rpc_read_boundary.sql',
    'utf8',
  )

  it('uses only the public business and service columns needed by the booking page', () => {
    expect(page).toContain(".select('id, name, slug')")
    expect(page).toContain(".select('id, business_id, name, description, duration_minutes, price, color')")
    expect(page).not.toContain(".from('staff')")
    expect(page).not.toContain(".select('*')")
  })

  it('reads availability using only non-identifying appointment fields', () => {
    expect(page).toContain(".select('start_time, end_time, staff_id, status')")
    expect(page).toContain(".from('appointments')")
    expect(page).not.toContain(".select('booking_reference")
    expect(page).not.toContain('client_id')
    expect(page).not.toContain(".select('*')")
    expect(page).toContain('selectedDate.getFullYear()')
    expect(page).not.toContain("selectedDate.toISOString().split('T')[0]")
    expect(page).toContain('slotStart > now')
    expect(page).toContain(".gt('end_time', dayStart.toISOString())")
  })

  it('limits anonymous rows to public booking businesses and active services', () => {
    expect(migration).toContain('CREATE POLICY public_booking_catalog_read ON public.businesses')
    expect(migration).toContain('CREATE POLICY public_booking_services_read ON public.services')
    expect(migration).toContain('DROP POLICY IF EXISTS "services_business_select" ON public.services')
    expect(migration).toContain('CREATE POLICY public_booking_availability_read ON public.appointments')
    expect(migration).toContain("status IN ('confirmed', 'pending')")
    expect(migration).toContain('b.slug IS NOT NULL')
  })

  it('revokes broad anonymous grants and restores only column-level reads', () => {
    expect(migration).toContain('REVOKE SELECT ON TABLE public.appointments FROM anon')
    expect(migration).toContain('REVOKE SELECT ON TABLE public.businesses FROM anon')
    expect(migration).toContain('REVOKE SELECT ON TABLE public.services FROM anon')
    expect(migration).toContain('REVOKE SELECT ON TABLE public.clients FROM anon')
    expect(migration).toContain('REVOKE SELECT ON TABLE public.staff FROM anon')
    expect(migration).toContain('REVOKE SELECT (%s) ON TABLE public.%I FROM anon')
    expect(migration).toContain('GRANT SELECT (id, name, slug) ON TABLE public.businesses TO anon')
    expect(migration).toContain('GRANT SELECT (business_id, start_time, end_time, staff_id, status)')
  })

  it('removes legacy public writes and appointment-reference reads', () => {
    expect(migration).toContain('DROP POLICY IF EXISTS "clients_public_insert"')
    expect(migration).toContain('DROP POLICY IF EXISTS "clients_public_update"')
    expect(migration).toContain('DROP POLICY IF EXISTS "appointments_public_insert"')
    expect(migration).toContain('DROP POLICY IF EXISTS "appointments_public_select_by_ref"')
  })

  it('repairs the live clients.name schema and validates booking ownership', () => {
    expect(migration).toContain('ALTER TABLE public.clients ADD COLUMN IF NOT EXISTS name TEXT')
    expect(migration).toContain('INSERT INTO public.clients (business_id, name, email, phone)')
    expect(migration).not.toContain('clients.business_name')
    expect(migration).toContain('st.business_id = v_business_id')
    expect(migration).toContain('pg_advisory_xact_lock')
    expect(migration).toContain('p_start_time <= now()')
    expect(migration).toContain('REVOKE ALL ON FUNCTION public.book_appointment_by_slug')
  })
})
