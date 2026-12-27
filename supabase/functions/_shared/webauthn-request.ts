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

function isRecord(value: unknown): value is Record<string, unknown> {
  return Boolean(value) && typeof value === 'object' && !Array.isArray(value)
}

function isNonEmptyString(value: unknown): value is string {
  return typeof value === 'string' && value.length > 0
}

function isAuthenticatorResponse(
  value: unknown,
  action: 'verify-registration' | 'verify-authentication',
): value is Record<string, unknown> {
  if (!isRecord(value) ||
    !isNonEmptyString(value.id) ||
    !isNonEmptyString(value.rawId) ||
    value.type !== 'public-key' ||
    !isRecord(value.response) ||
    !isRecord(value.clientExtensionResults)) {
    return false
  }

  const payload = value.response
  if (!isNonEmptyString(payload.clientDataJSON)) return false

  if (action === 'verify-registration') {
    return isNonEmptyString(payload.attestationObject)
  }

  return isNonEmptyString(payload.authenticatorData) &&
    isNonEmptyString(payload.signature) &&
    (payload.userHandle === undefined || payload.userHandle === null || typeof payload.userHandle === 'string')
}

export function parseWebAuthnRequest(value: unknown):
  | { ok: true; value: WebAuthnRequest }
  | { ok: false; error: string } {
  if (!isRecord(value)) {
    return { ok: false, error: 'Request body must be a JSON object.' }
  }

  const body = value
  if (typeof body.action !== 'string' || !ACTIONS.has(body.action as WebAuthnAction)) {
    return { ok: false, error: 'Unsupported passkey action.' }
  }

  const action = body.action as WebAuthnAction
  if (Object.keys(body).some((key) => !ALLOWED_KEYS[action].has(key))) {
    return { ok: false, error: 'Request contains unsupported fields.' }
  }

  if (action === 'verify-registration' || action === 'verify-authentication') {
    if (!isAuthenticatorResponse(body.response, action)) {
      return { ok: false, error: 'A valid authenticator response is required.' }
    }
  }

  if (action === 'verify-registration' && body.deviceName !== undefined &&
    (typeof body.deviceName !== 'string' || body.deviceName.length > 120)) {
    return { ok: false, error: 'Device name must be 120 characters or fewer.' }
  }

  if (action === 'generate-authentication-options' && body.email !== undefined &&
    (typeof body.email !== 'string' || body.email.length > 254 ||
     !/^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$/.test(body.email))) {
    return { ok: false, error: 'A valid email address is required.' }
  }

  return { ok: true, value: body as unknown as WebAuthnRequest }
}
