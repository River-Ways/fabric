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
    expect(bookingPage).toContain('slotStart > now')
    expect(bookingPage).toContain('Choose a future appointment time.')
  })

  it('uses the live businesses.name column for the public display name', () => {
    expect(boundaryMigration).toMatch(/SELECT\s+b\.id,\s*b\.slug,\s*b\.name\s+INTO/i)
    expect(boundaryMigration).not.toContain('b.business_name')
    expect(boundaryMigration).toContain("'business_name', v_business_name")
  })

  it('revokes every direct anonymous privilege on tenant booking tables', () => {
    for (const table of ['businesses', 'appointments', 'clients', 'services', 'staff']) {
      expect(boundaryMigration).toContain('REVOKE ALL ON TABLE public.' + table + ' FROM anon')
    }
  })

  it('allows anonymous access only to public metadata and availability reads', () => {
    expect(boundaryMigration).toContain('GRANT EXECUTE ON FUNCTION public.get_public_booking_data_by_slug(TEXT) TO anon')
    expect(boundaryMigration).toContain('GRANT EXECUTE ON FUNCTION public.get_public_booking_availability(TEXT, UUID, TIMESTAMPTZ, TIMESTAMPTZ, UUID) TO anon')
    expect(boundaryMigration).not.toMatch(/GRANT EXECUTE ON FUNCTION public\\.book_appointment_by_slug\\([^;]*\\) TO (?:anon|PUBLIC)/i)
  })

  it('keeps anonymous booking writes disabled until abuse controls exist', () => {
    expect(boundaryMigration).not.toContain('GRANT EXECUTE ON FUNCTION public.book_appointment_by_slug(TEXT, UUID, TEXT, TEXT, TIMESTAMPTZ, TEXT, TEXT, UUID) TO anon')
    expect(boundaryMigration).toContain('GRANT EXECUTE ON FUNCTION public.book_appointment_by_slug(TEXT, UUID, TEXT, TEXT, TIMESTAMPTZ, TEXT, TEXT, UUID) TO authenticated')
    expect(bookingPage).toContain('supabase.auth.getSession()')
    expect(bookingPage).toContain('Online booking is not yet available to public visitors.')
    expect(boundaryMigration).toContain('REVOKE ALL ON FUNCTION public.book_appointment_by_slug(TEXT, UUID, TEXT, TEXT, TIMESTAMPTZ, TEXT, TEXT, UUID) FROM PUBLIC')
    expect(boundaryMigration).toContain('s.business_id = v_business_id')
    expect(boundaryMigration).toContain('COALESCE(s.is_active, s.active, true) IS TRUE')
    expect(boundaryMigration).toContain("RAISE EXCEPTION 'staff member not available'")
  })

  it('keeps every public SECURITY DEFINER function on a pinned search_path', () => {
    expect(boundaryMigration.match(/SET search_path = public, pg_temp/g)?.length).toBeGreaterThanOrEqual(3)
  })

  it('does not claim that an email was sent when no email is dispatched', () => {
    expect(bookingPage).not.toContain('A confirmation email has been sent')
    expect(bookingPage).toContain('Save this booking reference')
  })
})
