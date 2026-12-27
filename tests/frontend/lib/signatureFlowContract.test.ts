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

  it('does not leave signing actions available for terminal request states', () => {
    expect(page).toContain("r.status === 'voided'")
    expect(page).toContain("r.status === 'declined' || s.status === 'declined'")
    expect(page).toContain("r.status === 'signed' || s.status === 'signed'")
    expect(page).toContain("r.status === 'pending' || r.status === 'viewed' || r.status === 'partially_signed'")
  })


  it('does not disclose other signers personal data through a public bearer token', () => {
    const privacyMigration = readFileSync('supabase/migrations/20261227070000_signature_signer_data_minimization.sql', 'utf8')
    expect(privacyMigration).toContain("'order_index', s.order_index")
    expect(privacyMigration).toContain("'status', s.status")
    expect(privacyMigration).not.toContain("'email', s.email")
    expect(privacyMigration).not.toContain("'signature_image_url', s.signature_image_url")
    expect(privacyMigration).not.toContain("'id', s.id")
  })

})
