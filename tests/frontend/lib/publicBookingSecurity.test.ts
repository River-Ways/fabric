import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'

const page = readFileSync('src/pages/PublicAppointments.tsx', 'utf8')

describe('public booking security boundary', () => {
  it('loads only the selected business public projection through its RPC', () => {
    expect(page).toContain("supabase.rpc('get_public_booking_page'")
    expect(page).toContain("if (!slug)")
    expect(page).not.toMatch(/\.from\(\s*['"]businesses['"]\s*\)/)
    expect(page).not.toMatch(/\.from\(\s*['"]services['"]\s*\)/)
    expect(page).not.toMatch(/\.from\(\s*['"]staff['"]\s*\)/)
  })

  it('requests availability as booleans without reading appointment rows', () => {
    expect(page).toContain("supabase.rpc('get_public_booking_availability'")
    expect(page).toContain('slot_index')
    expect(page).toContain('row.available === true')
    expect(page).not.toMatch(/\.from\(\s*['"]appointments['"]\s*\)/)
  })

  it('submits booking through the tenant-validating write RPC', () => {
    expect(page).toContain("supabase.rpc('book_appointment_by_slug'")
    expect(page).toContain('p_business_slug: business.slug')
    expect(page).not.toMatch(/\.from\(\s*['"]clients['"]\s*\)/)
    expect(page).not.toMatch(/\.from\(\s*['"]appointments['"]\s*\)/)
  })

  it('does not claim that an unimplemented confirmation email was sent', () => {
    expect(page).not.toMatch(/confirmation email has been sent/i)
    expect(page).toContain('Keep your booking reference for your records')
  })
})
