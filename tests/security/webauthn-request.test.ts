import { describe, expect, it } from 'vitest'
import { parseWebAuthnRequest } from '../../supabase/functions/_shared/webauthn-request'

const registrationResponse = {
  id: 'credential',
  rawId: 'Y3JlZGVudGlhbA',
  type: 'public-key',
  response: { clientDataJSON: 'Y2xpZW50', attestationObject: 'YXR0ZXN0YXRpb24' },
  clientExtensionResults: {},
}

const authenticationResponse = {
  id: 'credential',
  rawId: 'Y3JlZGVudGlhbA',
  type: 'public-key',
  response: {
    clientDataJSON: 'Y2xpZW50',
    authenticatorData: 'YXV0aGVudGljYXRvcg',
    signature: 'c2lnbmF0dXJl',
    userHandle: null,
  },
  clientExtensionResults: {},
}

describe('WebAuthn request schema', () => {
  it('accepts each supported action with its allowed fields', () => {
    expect(parseWebAuthnRequest({ action: 'generate-registration-options' }).ok).toBe(true)
    expect(parseWebAuthnRequest({ action: 'verify-registration', response: registrationResponse, deviceName: 'Laptop' }).ok).toBe(true)
    expect(parseWebAuthnRequest({ action: 'generate-authentication-options', email: 'owner@example.com' }).ok).toBe(true)
    expect(parseWebAuthnRequest({ action: 'verify-authentication', response: authenticationResponse }).ok).toBe(true)
  })

  it('rejects non-object bodies and unknown actions', () => {
    expect(parseWebAuthnRequest([]).ok).toBe(false)
    expect(parseWebAuthnRequest(null).ok).toBe(false)
    expect(parseWebAuthnRequest({ action: 'admin' }).ok).toBe(false)
  })

  it('rejects unknown top-level fields instead of silently accepting mass assignment', () => {
    expect(parseWebAuthnRequest({ action: 'generate-registration-options', user_id: 'victim' })).toMatchObject({ ok: false })
    expect(parseWebAuthnRequest({ action: 'verify-registration', response: registrationResponse, role: 'admin' })).toMatchObject({ ok: false })
  })

  it('requires a structurally valid authenticator response for verification', () => {
    expect(parseWebAuthnRequest({ action: 'verify-registration' })).toMatchObject({ ok: false })
    expect(parseWebAuthnRequest({ action: 'verify-authentication', response: {} })).toMatchObject({ ok: false })
    expect(parseWebAuthnRequest({
      action: 'verify-registration',
      response: { ...registrationResponse, response: { clientDataJSON: 'Y2xpZW50' } },
    })).toMatchObject({ ok: false })
    expect(parseWebAuthnRequest({
      action: 'verify-authentication',
      response: { ...authenticationResponse, response: { clientDataJSON: 'Y2xpZW50', authenticatorData: 'YXV0aA' } },
    })).toMatchObject({ ok: false })
    expect(parseWebAuthnRequest({
      action: 'verify-authentication',
      response: { ...authenticationResponse, type: 'password' },
    })).toMatchObject({ ok: false })
  })

  it('bounds optional device names and validates optional email addresses', () => {
    expect(parseWebAuthnRequest({ action: 'verify-registration', response: registrationResponse, deviceName: 'x'.repeat(121) })).toMatchObject({ ok: false })
    expect(parseWebAuthnRequest({ action: 'generate-authentication-options', email: 'not-an-email' })).toMatchObject({ ok: false })
  })
})
