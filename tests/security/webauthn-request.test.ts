import { describe, expect, it } from 'vitest'
import { parseWebAuthnRequest } from '../../supabase/functions/_shared/webauthn-request'

describe('WebAuthn request schema', () => {
  it('accepts each supported action with its allowed fields', () => {
    expect(parseWebAuthnRequest({ action: 'generate-registration-options' }).ok).toBe(true)
    expect(parseWebAuthnRequest({ action: 'verify-registration', response: { id: 'credential' }, deviceName: 'Laptop' }).ok).toBe(true)
    expect(parseWebAuthnRequest({ action: 'generate-authentication-options', email: 'owner@example.com' }).ok).toBe(true)
    expect(parseWebAuthnRequest({ action: 'verify-authentication', response: { id: 'credential' } }).ok).toBe(true)
  })

  it('rejects non-object bodies and unknown actions', () => {
    expect(parseWebAuthnRequest([]).ok).toBe(false)
    expect(parseWebAuthnRequest(null).ok).toBe(false)
    expect(parseWebAuthnRequest({ action: 'admin' }).ok).toBe(false)
  })

  it('rejects unknown top-level fields instead of silently accepting mass assignment', () => {
    expect(parseWebAuthnRequest({ action: 'generate-registration-options', user_id: 'victim' })).toMatchObject({ ok: false })
    expect(parseWebAuthnRequest({ action: 'verify-registration', response: {}, role: 'admin' })).toMatchObject({ ok: false })
  })

  it('requires an authenticator response and credential ID for verification', () => {
    expect(parseWebAuthnRequest({ action: 'verify-registration' })).toMatchObject({ ok: false })
    expect(parseWebAuthnRequest({ action: 'verify-authentication', response: {} })).toMatchObject({ ok: false })
  })

  it('bounds optional device names and validates optional email addresses', () => {
    expect(parseWebAuthnRequest({ action: 'verify-registration', response: {}, deviceName: 'x'.repeat(121) })).toMatchObject({ ok: false })
    expect(parseWebAuthnRequest({ action: 'generate-authentication-options', email: 'not-an-email' })).toMatchObject({ ok: false })
  })
})
