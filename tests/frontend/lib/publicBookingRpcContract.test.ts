import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

describe('public appointment RPC boundary', () => {
  const page = readFileSync('src/pages/PublicAppointments.tsx', 'utf8')
  const migration = readFileSync(
    'supabase/migrations/20261203190000_public_booking_rpc_read_boundary.sql',
    'utf8',
  )

  it('loads public business and service data through the scoped catalog RPC', () => {
    expect(page).toContain("supabase.rpc('get_public_booking_page'")
    expect(page).not.toContain(".from('businesses')")
    expect(page).not.toContain(".from('services')")
    expect(page).not.toContain(".from('staff')")
  })

  it('loads appointment availability through a narrow RPC, not table SELECT', () => {
    expect(page).toContain("supabase.rpc('get_public_booking_availability'")
    expect(page).not.toContain(".from('appointments')")
  })

  it('removes legacy anonymous booking policies and table privileges', () => {
    expect(migration).toContain('DROP POLICY IF EXISTS "clients_public_insert"')
    expect(migration).toContain('DROP POLICY IF EXISTS "clients_public_update"')
    expect(migration).toContain('DROP POLICY IF EXISTS "appointments_public_insert"')
    expect(migration).toContain('DROP POLICY IF EXISTS "appointments_public_select_by_ref"')
    expect(migration).toContain('REVOKE SELECT ON TABLE public.appointments FROM anon')
    expect(migration).toContain('REVOKE SELECT ON TABLE public.businesses FROM anon')
    expect(migration).toContain('REVOKE INSERT ON TABLE public.clients FROM anon')
  })

  it('grants anonymous execution only on the narrow public read RPCs', () => {
    expect(migration).toContain('GRANT EXECUTE ON FUNCTION public.get_public_booking_page(text) TO anon')
    expect(migration).toContain('GRANT EXECUTE ON FUNCTION public.get_public_booking_availability')
    expect(migration).toContain('SECURITY DEFINER')
    expect(migration).toContain('SET search_path = public, pg_temp')
  })
})
