import { describe, expect, it } from 'vitest'
import { readFileSync, readdirSync } from 'node:fs'

const bookingPage = readFileSync('src/pages/PublicAppointments.tsx', 'utf8')
const migrationName = readdirSync('supabase/migrations').find(name => name.endsWith('_public_booking_read_isolation.sql'))
if (!migrationName) throw new Error('public booking read isolation migration is missing')
const migration = readFileSync(\`supabase/migrations/\${migrationName}\`, 'utf8')

describe('public booking least-privilege contract', () => {
  it('loads the public business and service catalogue through the scoped RPC', () => {
    expect(bookingPage).toContain("supabase.rpc('get_public_booking_page'")
    expect(bookingPage).not.toContain(".from('businesses')")
    expect(bookingPage).not.toContain(".from('services')")
    expect(bookingPage).not.toContain(".from('staff')")
  })

  it('loads only busy time windows through the availability RPC', () => {
    expect(bookingPage).toContain("'get_public_booking_availability'")
    expect(bookingPage).not.toContain(".from('appointments')")
    expect(migration).toContain('RETURNS TABLE (start_time timestamptz, end_time timestamptz)')
    const availabilityBody = migration.split('CREATE OR REPLACE FUNCTION public.get_public_booking_availability')[1]
      ?.split('COMMENT ON FUNCTION public.get_public_booking_availability')[0] ?? ''
    expect(availabilityBody).not.toMatch(/client_id|booking_reference|notes|email|phone/i)
  })

  it('removes legacy public table policies and anonymous table privileges', () => {
    for (const policy of [
      'clients_public_update',
      'clients_public_insert',
      'appointments_public_select_by_ref',
      'appointments_public_insert',
    ]) expect(migration).toContain(\`DROP POLICY IF EXISTS "\${policy}"\`)

    for (const table of ['appointments', 'businesses', 'clients', 'services', 'staff']) {
      expect(migration).toMatch(new RegExp(\`REVOKE ALL PRIVILEGES ON TABLE public\\.\${table} FROM anon, PUBLIC\`, 'i'))
    }
  })

  it('keeps public booking operations behind explicitly granted SECURITY DEFINER RPCs', () => {
    expect(migration).toMatch(/FUNCTION public\.get_public_booking_page[\s\S]*?SECURITY DEFINER/i)
    expect(migration).toMatch(/FUNCTION public\.get_public_booking_availability[\s\S]*?SECURITY DEFINER/i)
    expect(migration).toContain('GRANT EXECUTE ON FUNCTION public.get_public_booking_page(text) TO anon, authenticated')
    expect(migration).toContain('GRANT EXECUTE ON FUNCTION public.get_public_booking_availability(text, uuid, timestamptz, timestamptz, uuid) TO anon, authenticated')
  })

  it('validates provider tenancy and serializes concurrent booking attempts', () => {
    expect(migration).toContain('st.business_id = v_business_id')
    expect(migration).toContain('pg_advisory_xact_lock')
    expect(migration).toContain('invalid booking details')
  })

  it('fails closed if availability cannot be verified', () => {
    expect(bookingPage).toContain('if (availabilityError || !Array.isArray(booked))')
    expect(bookingPage).toContain('available: false')
  })
})
