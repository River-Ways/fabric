import { describe, expect, it } from 'vitest'
import fs from 'node:fs'

const migrationName = fs.readdirSync('supabase/migrations').find(name => name.includes('public_booking_privilege_closure'))
if (!migrationName) throw new Error('Public booking privilege-closure migration is missing')
const migration = fs.readFileSync(`supabase/migrations/${migrationName}`, 'utf8')
const page = fs.readFileSync('src/pages/PublicAppointments.tsx', 'utf8')

describe('public booking security boundary', () => {
  it('removes direct anonymous table policies and grants', () => {
    for (const policy of [
      'appointments_public_select_by_ref',
      'appointments_public_insert',
      'clients_public_insert',
      'clients_public_update',
    ]) {
      expect(migration).toMatch(new RegExp(`DROP POLICY IF EXISTS ["']${policy}["']`, 'i'))
    }

    for (const table of ['appointments', 'businesses', 'clients', 'services', 'staff']) {
      expect(migration).toMatch(new RegExp(`REVOKE ALL ON TABLE public\\.${table} FROM anon, PUBLIC`, 'i'))
    }
  })

  it('uses privacy-minimized RPCs instead of direct tenant-table reads', () => {
    expect(page).toContain('get_public_booking_page_by_slug')
    expect(page).toContain('get_public_booking_slots_by_slug')
    expect(page).toContain('book_appointment_by_slug')
    expect(page).not.toMatch(/\.from\(['"](?:businesses|services|appointments)['"]\)/)
  })

  it('bounds availability queries and returns only slot indexes and booleans', () => {
    expect(migration).toMatch(/RETURNS TABLE \(slot_index integer, available boolean\)/i)
    expect(migration).toMatch(/cardinality\(p_slot_starts\) > 17/i)
    expect(migration).toMatch(/candidate\.slot_start > now\(\)/i)
    expect(migration).toContain('array_position(p_slot_starts, NULL) IS NOT NULL')
    expect(migration).toContain("v_max_slot > now() + interval '365 days'")
  })

  it('keeps public booking RPC execution explicit and server-authoritative', () => {
    expect(migration).toMatch(/SECURITY DEFINER/i)
    expect(migration).toMatch(/GRANT EXECUTE ON FUNCTION public\.book_appointment_by_slug/i)
    expect(migration).toMatch(/staff member not available/i)
    expect(migration).toMatch(/booking time must be in the future/i)
    expect(migration).toMatch(/FOR UPDATE/i)
    expect(migration).toContain('SET search_path TO pg_catalog, public, pg_temp')
    expect(migration).toContain('USING (business_id IN (SELECT business_id FROM public.get_current_staff()))')
  })
})
