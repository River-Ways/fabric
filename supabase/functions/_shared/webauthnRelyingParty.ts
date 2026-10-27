// WebAuthn relying-party configuration.
//
// A passkey is bound to a relying-party ID (an effective domain) at creation
// time, and every later assertion must match it exactly. If the RP ID does not
// match the page the browser is on, the browser refuses the ceremony. If it
// matches the page but not the value used at registration, the assertion is
// rejected. So a wrong RP ID is not a cosmetic misconfiguration — it makes the
// feature unusable in the environment where it is wrong.
//
// The previous implementation defaulted to `localhost` when WEBAUTHN_RP_ID was
// unset, which meant an unconfigured production deployment silently advertised
// an RP ID that can never match app.avenize.com. Production is now the default
// and localhost requires an explicit opt-in, so a missing variable fails
// towards the value that can actually work in production rather than the one
// that only works on a developer's machine.
//
// Kept dependency-free and pure so it is testable without a running Edge
// runtime (see webauthnRelyingParty.test.ts).

/** The effective domain of the production application. */
export const PRODUCTION_RP_ID = 'app.avenize.com'

/** Origins that may complete a ceremony against the production RP ID. */
export const PRODUCTION_ORIGINS: readonly string[] = ['https://app.avenize.com']

/** The RP ID a developer's browser can satisfy on a local dev server. */
export const LOCAL_RP_ID = 'localhost'

/** Local dev origins. Never merged into the production set. */
export const LOCAL_ORIGINS: readonly string[] = [
  'http://localhost:5173',
  'http://localhost:3000',
  'http://127.0.0.1:5173',
]

export interface RelyingPartyEnv {
  WEBAUTHN_RP_ID?: string | null
  WEBAUTHN_ORIGINS?: string | null
  /** Must be exactly "true" to permit localhost. Any other value denies it. */
  WEBAUTHN_ALLOW_LOCALHOST?: string | null
}

export interface RelyingPartyConfig {
  rpID: string
  origins: string[]
  /** True when the resolved configuration targets a local dev server. */
  isLocal: boolean
}

function parseList(raw: string | null | undefined): string[] {
  if (!raw) return []
  return raw.split(',').map((s) => s.trim()).filter(Boolean)
}

/**
 * Resolve the relying party for the current environment.
 *
 * Precedence:
 *   1. An explicit WEBAUTHN_RP_ID always wins, with WEBAUTHN_ORIGINS as its
 *      origin set (falling back to the production origin for that RP ID).
 *   2. Otherwise, localhost ONLY when WEBAUTHN_ALLOW_LOCALHOST === "true".
 *   3. Otherwise, production.
 *
 * Origins are derived from the resolved RP ID, so the two can never disagree —
 * a mismatch between them is the failure mode this module exists to prevent.
 */
export function resolveRelyingParty(env: RelyingPartyEnv): RelyingPartyConfig {
  const explicitRpID = env.WEBAUTHN_RP_ID?.trim()
  const explicitOrigins = parseList(env.WEBAUTHN_ORIGINS)

  if (explicitRpID) {
    return {
      rpID: explicitRpID,
      origins: explicitOrigins.length ? explicitOrigins : defaultOriginsFor(explicitRpID),
      isLocal: isLocalHost(explicitRpID),
    }
  }

  // No explicit RP ID. Only an explicit opt-in unlocks the localhost default,
  // so an unconfigured production deployment cannot silently serve it.
  if (env.WEBAUTHN_ALLOW_LOCALHOST === 'true') {
    return {
      rpID: LOCAL_RP_ID,
      origins: explicitOrigins.length ? explicitOrigins : [...LOCAL_ORIGINS],
      isLocal: true,
    }
  }

  return {
    rpID: PRODUCTION_RP_ID,
    origins: explicitOrigins.length ? explicitOrigins : [...PRODUCTION_ORIGINS],
    isLocal: false,
  }
}

/** The origin(s) that can satisfy a given RP ID when none are configured. */
export function defaultOriginsFor(rpID: string): string[] {
  if (isLocalHost(rpID)) return [...LOCAL_ORIGINS]
  return [`https://${rpID}`]
}

export function isLocalHost(rpID: string): boolean {
  return rpID === 'localhost' || rpID === '127.0.0.1' || rpID === '[::1]'
}
