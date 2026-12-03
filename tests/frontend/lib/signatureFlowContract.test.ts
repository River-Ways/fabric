import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const migration = readFileSync('supabase/migrations/20261011130000_signature_token_expiry_state_guard.sql', 'utf8')
const page = readFileSync('src/pages/SignDocument.tsx', 'utf8')

describe('public signature token contract', () => {
  it('keeps the public bearer-token read and mutation RPCs callable by anon', () => {
    expect(migration).toContain('GRANT EXECUTE ON FUNCTION public.get_signature_request_by_token(text) TO anon, authenticated, service_role')
    expect(migration).toContain('GRANT EXECUTE ON FUNCTION public.record_signature(text, text, inet, text) TO anon, authenticated, service_role')
  })

  it('hides draft, expired, and voided request contents from the public lookup', () => {
    expect(migration).toContain("AND (expires_at IS NULL OR expires_at > now())")
    expect(migration).toContain("AND status IN ('pending', 'viewed', 'partially_signed', 'signed', 'declined')")
  })

  it('does not claim that an unverified client IP address is recorded', () => {
    expect(page).toContain('Your signature and timestamp are recorded for legal verification.')
    expect(page).not.toContain('IP address')
  })

  it('does not leave signing actions available for terminal request states', () => {
    expect(page).toContain("r.status === 'voided'")
    expect(page).toContain("r.status === 'declined' || s.status === 'declined'")
    expect(page).toContain("r.status === 'signed' || s.status === 'signed'")
    expect(page).toContain("r.status === 'pending' || r.status === 'viewed' || r.status === 'partially_signed'")
  })
})
