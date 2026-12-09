import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const source = readFileSync(new URL('../../../src/pages/PublicAppointments.tsx', import.meta.url), 'utf8')

describe('public appointment booking access boundary', () => {
  it('loads the public booking surface through the slug-scoped RPC', () => {
    expect(source).toContain("supabase.rpc('booking_page_data'")
    expect(source).toContain('p_slug: slug ?? null')
  })

  it('does not query tenant tables directly from the anonymous browser client', () => {
    for (const table of ['businesses', 'services', 'staff', 'appointments', 'clients']) {
      expect(source).not.toMatch(new RegExp(String.raw`\\.from\\(\\s*['"]${table}['"]`))
    }
  })

  it('submits bookings only through the validated atomic booking RPC', () => {
    expect(source).toContain("supabase.rpc('book_appointment_by_slug'")
    expect(source).not.toMatch(/\\.from\\(['"]appointments['"]\\)[\\s\\S]{0,500}\\.(?:insert|upsert)\\(/)
  })

  it('keeps public availability to busy time windows without staff or customer identifiers', () => {
    expect(source).toContain('start_time: string; end_time: string')
    expect(source).not.toContain('staff_id: string | null')
    expect(source).not.toContain('setStaffMembers')
  })
})
