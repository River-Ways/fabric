export type WebAuthnAction =
  | 'generate-registration-options'
  | 'verify-registration'
  | 'generate-authentication-options'
  | 'verify-authentication'

export interface WebAuthnRequest {
  action: WebAuthnAction
  response?: Record<string, unknown>
  deviceName?: string
  email?: string
}

const ACTIONS = new Set<WebAuthnAction>([
  'generate-registration-options',
  'verify-registration',
  'generate-authentication-options',
  'verify-authentication',
])

const ALLOWED_KEYS: Record<WebAuthnAction, ReadonlySet<string>> = {
  'generate-registration-options': new Set(['action']),
  'verify-registration': new Set(['action', 'response', 'deviceName']),
  'generate-authentication-options': new Set(['action', 'email']),
  'verify-authentication': new Set(['action', 'response']),
}

export function parseWebAuthnRequest(value: unknown):
  | { ok: true; value: WebAuthnRequest }
  | { ok: false; error: string } {
  if (!value || typeof value !== 'object' || Array.isArray(value)) {
    return { ok: false, error: 'Request body must be a JSON object.' }
  }

  const body = value as Record<string, unknown>
  if (typeof body.action !== 'string' || !ACTIONS.has(body.action as WebAuthnAction)) {
    return { ok: false, error: 'Unsupported passkey action.' }
  }

  const action = body.action as WebAuthnAction
  if (Object.keys(body).some((key) => !ALLOWED_KEYS[action].has(key))) {
    return { ok: false, error: 'Request contains unsupported fields.' }
  }

  if (action === 'verify-registration' || action === 'verify-authentication') {
    if (!body.response || typeof body.response !== 'object' || Array.isArray(body.response)) {
      return { ok: false, error: 'A valid authenticator response is required.' }
    }
    if (action === 'verify-authentication' &&
      (typeof (body.response as Record<string, unknown>).id !== 'string' ||
       !(body.response as Record<string, unknown>).id)) {
      return { ok: false, error: 'Authenticator credential ID is required.' }
    }
  }

  if (action === 'verify-registration' && body.deviceName !== undefined &&
    (typeof body.deviceName !== 'string' || body.deviceName.length > 120)) {
    return { ok: false, error: 'Device name must be 120 characters or fewer.' }
  }

  if (action === 'generate-authentication-options' && body.email !== undefined &&
    (typeof body.email !== 'string' || body.email.length > 254 ||
     !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(body.email))) {
    return { ok: false, error: 'A valid email address is required.' }
  }

  return { ok: true, value: body as unknown as WebAuthnRequest }
}
