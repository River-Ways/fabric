import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'
// webauthn — internal passkey ceremonies (Avenize-first: no Auth0/Clerk/Okta).
//
// Flow: browser WebAuthn API -> THIS function (server-side cryptographic
// verification via @simplewebauthn/server, running in our own Supabase Edge
// runtime) -> Postgres credential registry.
//
// Security:
//   - All signature/origin/RP-ID/counter verification happens HERE, server-side.
//   - Challenges are single-use + 5-minute TTL, stored client-denied (service role only).
//   - Counter monotonicity enforced — a cloned authenticator regresses and is rejected.
//   - Passkey login mints a session ONLY after a valid assertion, via a one-time
//     magiclink token exchanged client-side. No password equivalent is exposed.
//   - Authentication challenges are one-time and failures are logged to
//     webauthn_audit_log. The custom ceremony consumes server-only limits keyed
//     by a hashed Cloudflare client IP; client-supplied emails never key lockouts.

import { createClient } from "npm:@supabase/supabase-js@2.112.3"
import {
  generateRegistrationOptions,
  verifyRegistrationResponse,
  generateAuthenticationOptions,
  verifyAuthenticationResponse,
} from "npm:@simplewebauthn/server@13"
import { consumePasskeyRateLimit } from '../_shared/passkey-rate-limit.ts'
import { verifyTurnstileToken } from '../_shared/turnstile.ts'

function corsHeaders(origin: string | null) {
  const allowed = !!origin && expectedOrigins().includes(origin)
  return {
    'Access-Control-Allow-Origin': allowed ? origin! : 'null',
    'Vary': 'Origin',
    'Access-Control-Allow-Headers': 'authorization, content-type',
    'Access-Control-Allow-Methods': 'POST, OPTIONS',
  }
}

const RP_NAME = 'Avenize'
const CHALLENGE_TTL_MS = 5 * 60 * 1000

function envList(name: string, fallback: string[]): string[] {
  const raw = Deno.env.get(name)
  return raw ? raw.split(',').map((s) => s.trim()).filter(Boolean) : fallback
}

function rpID(): string {
  return Deno.env.get('WEBAUTHN_RP_ID') || 'avenize.com'
}

function expectedOrigins(): string[] {
  return envList('WEBAUTHN_ORIGINS', [
    'http://localhost:5173',
    'https://app.avenize.com',
    'https://avenize.com',
    'https://www.avenize.com',
  ])
}

function adminClient() {
  return createClient(
    Deno.env.get('SUPABASE_URL')!,
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
  )
}

function json(body: unknown, status = 200, origin: string | null = null) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders(origin), 'Content-Type': 'application/json' },
  })
}

async function callerUser(req: Request) {
  const auth = req.headers.get('Authorization') || ''
  const jwt = auth.replace(/^Bearer\s+/i, '')
  if (!jwt) return null
  const { data } = await adminClient().auth.getUser(jwt)
  return data?.user ?? null
}

// Atomically consume a challenge: only one request can mark it used.
interface ChallengeRow { challenge: string; user_id: string | null; email: string | null }

async function consumeChallenge(kind: string): Promise<ChallengeRow | null> {
  const sb = adminClient()
  const { data } = await sb
    .from('webauthn_challenges')
    .update({ used_at: new Date().toISOString() })
    .eq('kind', kind)
    .is('used_at', null)
    .gt('expires_at', new Date().toISOString())
    .order('created_at', { ascending: false })
    .limit(1)
    .select('challenge, user_id, email')
  return (data?.[0] as ChallengeRow) ?? null
}

async function audit(entry: Record<string, unknown>) {
  try {
    await adminClient().from('webauthn_audit_log').insert(entry)
  } catch { /* audit must never break the ceremony */ }
}

function isPasskeyResponse(value: unknown): value is Record<string, unknown> & {
  id: string
  rawId: string
  type: 'public-key'
  response: Record<string, unknown>
  clientExtensionResults: Record<string, unknown>
} {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return false
  const response = value as Record<string, unknown>
  return typeof response.id === 'string' && response.id.length <= 1024
    && typeof response.rawId === 'string' && response.rawId.length <= 1024
    && response.type === 'public-key'
    && !!response.response && typeof response.response === 'object' && !Array.isArray(response.response)
    && !!response.clientExtensionResults && typeof response.clientExtensionResults === 'object' && !Array.isArray(response.clientExtensionResults)
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get('origin')
  const respond = (body: unknown, status = 200) => json(body, status, origin)

  if (req.method === 'OPTIONS') {
    if (origin && !expectedOrigins().includes(origin)) return new Response('Forbidden', { status: 403 })
    return new Response('ok', { headers: corsHeaders(origin) })
  }
  if (origin && !expectedOrigins().includes(origin)) return respond({ error: 'Origin not allowed' }, 403)
  if (req.method !== 'POST') return respond({ error: 'Method not allowed' }, 405)

  const parsedBody = await parseStrictJsonObject(req)
  if (!parsedBody.ok) return respond({ error: parsedBody.error }, parsedBody.status)
  const body = parsedBody.value
  const action = typeof body.action === 'string' ? body.action : ''
  const actionFields: Record<string, readonly string[]> = {
    'generate-registration-options': ['action'],
    'verify-registration': ['action', 'response', 'deviceName'],
    'generate-authentication-options': ['action', 'email', 'turnstileToken'],
    'verify-authentication': ['action', 'response'],
  }
  const allowedFields = actionFields[action]
  if (!allowedFields) return respond({ error: 'Unknown action' }, 400)
  if (rejectUnknownFields(body, allowedFields).length) return respond({ error: 'Unknown request fields' }, 400)
  const passkeyResponse = isPasskeyResponse(body.response) ? body.response : null
  if (['verify-registration', 'verify-authentication'].includes(action) && !passkeyResponse) return respond({ error: 'A valid passkey response is required' }, 400)
  if (action === 'verify-registration' && body.deviceName !== undefined && (typeof body.deviceName !== 'string' || body.deviceName.length > 100)) return respond({ error: 'deviceName is invalid' }, 400)
  if (action === 'generate-authentication-options' && body.email !== undefined && (typeof body.email !== 'string' || body.email.length > 254)) return respond({ error: 'email is invalid' }, 400)
  if (action === 'generate-authentication-options' && body.turnstileToken !== undefined && (typeof body.turnstileToken !== 'string' || body.turnstileToken.length > 2048)) return respond({ error: 'turnstileToken is invalid' }, 400)
  const sb = adminClient()

  try {
    // ------------------------------------------------------------------
    // REGISTRATION — the user must already be signed in (a passkey is added
    // to an existing account, never used to create one).
    // ------------------------------------------------------------------
    if (action === 'generate-registration-options') {
      const user = await callerUser(req)
      if (!user) return respond({ error: 'Sign in first to add a passkey.' }, 401)

      const { data: existing } = await sb
        .from('webauthn_credentials')
        .select('credential_id, transports')
        .eq('user_id', user.id)
        .is('revoked_at', null)

      const options = await generateRegistrationOptions({
        rpName: RP_NAME,
        rpID: rpID(),
        userName: user.email ?? user.id,
        attestationType: 'none',
        excludeCredentials: (existing || []).map((c: any) => ({
          id: c.credential_id,
          transports: c.transports || [],
        })),
        authenticatorSelection: {
          residentKey: 'preferred',      // discoverable — enables passwordless login
          userVerification: 'preferred',
        },
      })

      await sb.from('webauthn_challenges').insert({
        challenge: options.challenge,
        user_id: user.id,
        kind: 'registration',
        expires_at: new Date(Date.now() + CHALLENGE_TTL_MS).toISOString(),
      })
      await audit({ user_id: user.id, event_type: 'registration_started' })
      return respond(options)
    }

    if (action === 'verify-registration') {
      const user = await callerUser(req)
      if (!user) return respond({ error: 'Sign in first to add a passkey.' }, 401)

      const challenge = await consumeChallenge('registration')
      if (!challenge || challenge.user_id !== user.id) {
        await audit({ user_id: user.id, event_type: 'registration_failed', detail: { reason: 'challenge_invalid' } })
        return respond({ error: 'Challenge expired or already used. Try again.' }, 400)
      }

      const verification = await verifyRegistrationResponse({
        response: passkeyResponse as unknown as Parameters<typeof verifyRegistrationResponse>[0]["response"],
        expectedChallenge: challenge.challenge,
        expectedOrigin: expectedOrigins(),
        expectedRPID: rpID(),
      })
      const { verified, registrationInfo } = verification
      if (!verified || !registrationInfo) {
        await audit({ user_id: user.id, event_type: 'registration_failed', detail: { reason: 'attestation_rejected' } })
        return respond({ error: 'Passkey verification failed.' }, 400)
      }

      const { credential, credentialBackedUp, aaguid } = registrationInfo
      const { error: insErr } = await sb.from('webauthn_credentials').insert({
        user_id: user.id,
        credential_id: credential.id,
        public_key: Buffer.from(credential.publicKey).toString('base64url'),
        counter: credential.counter,
        transports: credential.transports || [],
        device_name: body.deviceName || null,
        backed_up: credentialBackedUp,
        aaguid: aaguid || null,
      })
      if (insErr) {
        await audit({ user_id: user.id, event_type: 'registration_failed', detail: { reason: insErr.message } })
        return respond({ error: 'That passkey is already registered.' }, 409)
      }
      await audit({ user_id: user.id, credential_id: credential.id, event_type: 'registration_verified' })
      return respond({ verified: true })
    }

    // ------------------------------------------------------------------
    // AUTHENTICATION — passwordless login via discoverable credential.
    // On success, mint a one-time magiclink token the client exchanges for
    // a session. Rate-limited like a password login.
    // ------------------------------------------------------------------
    if (action === 'generate-authentication-options') {
      const email = typeof body.email === 'string' ? body.email.toLowerCase().trim() : ''
      const limit = await consumePasskeyRateLimit(req.headers, sb, 'passkey_challenge', {
        maxAttempts: 30, windowSeconds: 60, lockoutSeconds: 60,
      })
      if (!limit.allowed) return respond({
        error: limit.status === 503 ? 'Passkey authentication is temporarily unavailable.' : 'Too many passkey attempts. Try again shortly.',
        retry_after: limit.retryAfter,
      }, limit.status)

      const turnstileOk = await verifyTurnstileToken({
        token: body.turnstileToken,
        secret: Deno.env.get('TURNSTILE_SECRET_KEY'),
        required: Deno.env.get('TURNSTILE_REQUIRED') === 'true',
        remoteIp: req.headers.get('cf-connecting-ip'),
        origin,
        allowedOrigins: expectedOrigins(),
      })
      if (!turnstileOk) {
        await audit({ event_type: 'authentication_failed', detail: { reason: 'turnstile_rejected' } })
        return respond({ error: 'Complete the security check and try again.' }, 403)
      }

      const options = await generateAuthenticationOptions({
        rpID: rpID(),
        userVerification: 'preferred',
        // Empty allowCredentials = discoverable-credential (usernameless) login.
        allowCredentials: [],
      })

      await sb.from('webauthn_challenges').insert({
        challenge: options.challenge,
        email: email || null,
        kind: 'authentication',
        expires_at: new Date(Date.now() + CHALLENGE_TTL_MS).toISOString(),
      })
      return respond(options)
    }

    if (action === 'verify-authentication') {
      const limit = await consumePasskeyRateLimit(req.headers, sb, 'passkey_login', {
        maxAttempts: 10, windowSeconds: 300, lockoutSeconds: 900,
      })
      if (!limit.allowed) return respond({
        error: limit.status === 503 ? 'Passkey authentication is temporarily unavailable.' : 'Too many passkey attempts. Try again later.',
        retry_after: limit.retryAfter,
      }, limit.status)

      const challenge = await consumeChallenge('authentication')
      if (!challenge) {
        return respond({ error: 'Challenge expired or already used. Try again.' }, 400)
      }

      const credentialID = typeof passkeyResponse?.id === 'string' ? passkeyResponse.id : ''
      const { data: cred } = await sb
        .from('webauthn_credentials')
        .select('*')
        .eq('credential_id', credentialID)
        .is('revoked_at', null)
        .maybeSingle()
      if (!cred) {
        await audit({ credential_id: credentialID, event_type: 'authentication_failed', detail: { reason: 'unknown_credential' } })
        return respond({ error: 'Unknown passkey.' }, 401)
      }

      let verification
      try {
        verification = await verifyAuthenticationResponse({
          response: passkeyResponse as unknown as Parameters<typeof verifyAuthenticationResponse>[0]["response"],
          expectedChallenge: challenge.challenge,
          expectedOrigin: expectedOrigins(),
          expectedRPID: rpID(),
          credential: {
            id: cred.credential_id,
            publicKey: Uint8Array.from(atob(cred.public_key.replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0)),
            counter: cred.counter,
            transports: cred.transports || [],
          },
        })
      } catch (e) {
        await audit({ user_id: cred.user_id, credential_id: cred.credential_id, event_type: 'authentication_failed', detail: { reason: String(e) } })
        return respond({ error: 'Passkey verification failed.' }, 401)
      }

      const { verified, authenticationInfo } = verification
      if (!verified) {
        await audit({ user_id: cred.user_id, credential_id: cred.credential_id, event_type: 'authentication_failed', detail: { reason: 'assertion_rejected' } })
        return respond({ error: 'Passkey verification failed.' }, 401)
      }

      // Clone detection: the authenticator's counter must move FORWARD.
      if (authenticationInfo.newCounter <= cred.counter && cred.counter > 0) {
        await audit({ user_id: cred.user_id, credential_id: cred.credential_id, event_type: 'counter_regression_detected', detail: { stored: cred.counter, received: authenticationInfo.newCounter } })
        return respond({ error: 'This passkey failed its integrity check. Use another sign-in method.' }, 401)
      }

      await sb
        .from('webauthn_credentials')
        .update({ counter: authenticationInfo.newCounter, last_used_at: new Date().toISOString() })
        .eq('credential_id', cred.credential_id)

      // Mint a one-time session token for the verified user.
      const { data: authUser } = await sb.auth.admin.getUserById(cred.user_id)
      if (!authUser?.user?.email) return respond({ error: 'Account unavailable.' }, 500)
      const { data: link, error: linkErr } = await sb.auth.admin.generateLink({
        type: 'magiclink',
        email: authUser.user.email,
      })
      if (linkErr || !link?.properties?.hashed_token) {
        return respond({ error: 'Could not create a session. Try password sign-in.' }, 500)
      }

      await audit({ user_id: cred.user_id, credential_id: cred.credential_id, event_type: 'authentication_verified' })
      return respond({ verified: true, token_hash: link.properties.hashed_token, email: authUser.user.email })
    }

    return respond({ error: `Unknown action: ${action}` }, 400)
  } catch (e) {
    console.error('[webauthn]', e)
    return respond({ error: 'Internal error' }, 500)
  }
})
