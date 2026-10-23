import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

// Source-contract tests; these catch drift between the SQL RPC return shape,
// the customer portal caller, and the service's deliberately restricted API.
// Full behavior still requires a PG17 seeded/ACL-faithful test and a live E2E.
const portal = readFileSync(new URL('../../../src/pages/CustomerPortal.tsx', import.meta.url), 'utf8')
const sender = readFileSync(new URL('../../../supabase/functions/portal-invitation-send/index.ts', import.meta.url), 'utf8')
const model = readFileSync(new URL('../../../docs/data/AVENIZE_CANONICAL_DATA_MODEL.md', import.meta.url), 'utf8')
const app = readFileSync(new URL('../../../src/App.tsx', import.meta.url), 'utf8')
const invitePage = readFileSync(new URL('../../../src/pages/PortalInvitation.tsx', import.meta.url), 'utf8')

describe('canonical portal invitation contract', () => {
  it('uses the SQL RPC return key invitation_id instead of a row id', () => {
    expect(portal).toContain('invitation.invitation_id')
    expect(portal).toContain('body: { invitation_id: invitation.invitation_id }')
    // The create RPC returns invitation_id, while resend operates on a table
    // row whose primary key is id. Never forbid the valid resend usage.
    const createFlow = portal.split('const createInvitation = async () => {')[1]
      .split('const selectContact = (contact: Contact) => {')[0]
    expect(createFlow).not.toContain('invitation_id: invitation.id')
    expect(portal).toContain('body: { invitation_id: invitation.id }')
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

  it('pins the frontend origin to the email service default (runtime APP_URL remains an ops gate)', () => {
    const uiOrigin = portal.match(/const PORTAL_APP_ORIGIN = '([^']+)'/)?.[1]
    const serviceDefault = sender.match(/Deno\\.env\\.get\\('APP_URL'\\)\\|\\|'([^']+)'/)?.[1]
    expect(uiOrigin).toBe('https://app.avenize.com')
    expect(serviceDefault).toBe(uiOrigin)
    expect(sender).toContain("'app.avenize.com'")
  })

  it('routes the token link publicly before the SPA NotFound fallback', () => {
    expect(app).toContain("const PortalInvitation = lazy(() => import('./pages/PortalInvitation'))")
    const publicRoute = '<Route path="/portal/invite/:token" element={guarded(<PortalInvitation />)} />'
    expect(app).toContain(publicRoute)
    expect(app.indexOf(publicRoute)).toBeLessThan(app.indexOf('<Route path="*"'))
    expect(publicRoute).not.toContain('RequireAuth')
  })

  it('requires an explicit click rather than consuming the token on GET', () => {
    expect(invitePage).toContain('onClick={accept}')
    expect(invitePage).toContain("supabase.rpc('accept_portal_invitation'")
    expect(invitePage).toContain('state !== \'idle\'')
    expect(invitePage).toContain('const VALID_TOKEN = /^[a-f0-9]{64}$/i')
    expect(invitePage).toContain("setState('accepted')")
    const effect = invitePage.split('useEffect(() => {')[1].split('}, [token])')[0]
    expect(effect).not.toContain('accept()')
    expect(effect).not.toContain("supabase.rpc(")
  })

  it('treats reused/expired/invalid links as unavailable without claiming a session', () => {
    expect(invitePage).toContain('Invitation unavailable')
    expect(invitePage).toContain('Invitation accepted')
    expect(invitePage).toContain("setState('unavailable')")
    expect(invitePage).toContain('does not sign you')
    expect(invitePage).not.toContain('create_portal_session')
  })

})
