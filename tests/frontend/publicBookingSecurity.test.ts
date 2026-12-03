import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const read = (path: string) => readFileSync(new URL(path, import.meta.url), 'utf8')
const bookingPage = read('../../src/pages/PublicAppointments.tsx')
const boundaryMigration = read('../../supabase/migrations/20261203180000_public_booking_read_boundary.sql')

describe('public booking security boundary', () => {
  it('uses scoped RPCs instead of anonymous reads from tenant tables', () => {
    expect(bookingPage).toContain("supabase.rpc('get_public_booking_data_by_slug'")
    expect(bookingPage).toContain("supabase.rpc('get_public_booking_availability'")
    expect(bookingPage).not.toMatch(/\.from\('(businesses|services|staff|appointments)'\)/)
  })

  it('preserves the selected local calendar date when querying availability', () => {
    expect(bookingPage).toContain('selectedDate.getFullYear()')
    expect(bookingPage).toContain('selectedDate.getMonth() + 1')
    expect(bookingPage).toContain('selectedDate.getDate()')
    expect(bookingPage).not.toContain("selectedDate.toISOString().split('T')[0]")
  })

  it('requires an explicit booking slug and exposes only public catalogue fields', () => {
    expect(boundaryMigration).toContain("IF p_business_slug IS NULL OR btrim(p_business_slug) = '' THEN")
    expect(boundaryMigration).toContain("'business_name', v_business_name")
    expect(boundaryMigration).toContain("'duration_minutes', s.duration_minutes")
    expect(boundaryMigration).not.toContain("'email',")
    expect(boundaryMigration).not.toContain("'phone',")
  })

  it('bounds availability reads to one day and an active service for the requested tenant', () => {
    expect(boundaryMigration).toContain("p_end_time > p_start_time + INTERVAL '1 day'")
    expect(boundaryMigration).toContain('s.business_id = v_business_id')
    expect(boundaryMigration).toContain('s.is_active IS TRUE')
    expect(boundaryMigration).toContain('a.start_time < p_end_time')
    expect(boundaryMigration).toContain('a.end_time > p_start_time')
    expect(boundaryMigration).toContain('(p_staff_id IS NULL OR a.staff_id IS NULL OR a.staff_id = p_staff_id)')
    expect(boundaryMigration).not.toContain('staff_id UUID,')
    expect(boundaryMigration).toContain('SELECT a.start_time, a.end_time, a.status')
  })

  it('removes legacy anonymous table policies and direct privileges', () => {
    for (const policy of [
      'clients_public_insert',
      'clients_public_update',
      'appointments_public_insert',
      'appointments_public_select_by_ref',
    ]) expect(boundaryMigration).toContain(`DROP POLICY IF EXISTS "${policy}"`)

    for (const statement of [
      'REVOKE SELECT ON TABLE public.appointments FROM anon',
      'REVOKE INSERT ON TABLE public.appointments FROM anon',
      'REVOKE SELECT ON TABLE public.businesses FROM anon',
      'REVOKE INSERT ON TABLE public.clients FROM anon',
      'REVOKE UPDATE ON TABLE public.clients FROM anon',
      'REVOKE SELECT ON TABLE public.services FROM anon',
      'REVOKE SELECT ON TABLE public.staff FROM anon',
    ]) expect(boundaryMigration).toContain(statement)
  })

  it('grants anonymous execution only on the two narrow public read RPCs', () => {
    expect(boundaryMigration).toContain('GRANT EXECUTE ON FUNCTION public.get_public_booking_data_by_slug(TEXT) TO anon')
    expect(boundaryMigration).toContain('GRANT EXECUTE ON FUNCTION public.get_public_booking_availability(TEXT, UUID, TIMESTAMPTZ, TIMESTAMPTZ, UUID) TO anon')
    expect(boundaryMigration).toContain('REVOKE ALL ON FUNCTION public.get_public_booking_data_by_slug(TEXT) FROM PUBLIC')
    expect(boundaryMigration).toContain('REVOKE ALL ON FUNCTION public.get_public_booking_availability(TEXT, UUID, TIMESTAMPTZ, TIMESTAMPTZ, UUID) FROM PUBLIC')
    expect(boundaryMigration).toContain('SET search_path = public, pg_temp')
    expect(boundaryMigration).toContain('ALTER FUNCTION public.book_appointment_by_slug')
  })
})
