import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

// Source-contract tests; these catch drift between the SQL RPC return shape,
// the customer portal caller, and the service's deliberately restricted API.
// Full behavior still requires a PG17 seeded/ACL-faithful test and a live E2E.
const portal = readFileSync(new URL('../../../src/pages/CustomerPortal.tsx', import.meta.url), 'utf8')
const sender = readFileSync(new URL('../../../supabase/functions/portal-invitation-send/index.ts', import.meta.url), 'utf8')
const model = readFileSync(new URL('../../../docs/data/AVENIZE_CANONICAL_DATA_MODEL.md', import.meta.url), 'utf8')

describe('canonical portal invitation contract', () => {
  it('uses the SQL RPC return key invitation_id instead of a row id', () => {
    expect(portal).toContain('invitation.invitation_id')
    expect(portal).toContain('body: { invitation_id: invitation.invitation_id }')
    expect(portal).not.toContain('invitation_id: invitation.id')
  })

  it('does not send caller-controlled base_url to the email service', () => {
    expect(portal).not.toMatch(/base_url\s*:/)
    expect(sender).toContain("rejectUnknownFields(body,['invitation_id'])")
    expect(sender).toContain("Deno.env.get('APP_URL')")
    expect(sender).toContain('allowedHosts')
    expect(sender).not.toMatch(/body\.base_url/)
  })

  it('copies invitation URLs from the canonical Avenize app origin', () => {
    expect(portal).toContain("const PORTAL_APP_ORIGIN = 'https://app.avenize.com'")
    expect(portal).toContain('const url = portalInviteUrl(token)')
    expect(portal).not.toContain('window.location.origin')
    expect(sender).toContain('/portal/invite/')
  })

  it('protects the customer-to-contacts invariant', () => {
    expect(model).toContain('customers = contacts (no separate table)')
    expect(model).toContain('No `customers` table (use `contacts`)')
  })

  it('preserves failed-delivery fallback rather than claiming successful email', () => {
    expect(portal).toContain('if (emailError)')
    expect(portal).toContain('email delivery failed')
  })
})
