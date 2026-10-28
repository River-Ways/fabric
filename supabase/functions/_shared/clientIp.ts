// Trusted client IP resolution.
//
// WHY THIS EXISTS
// A forwarding header is attacker-controlled unless a trusted proxy strips it
// and substitutes its own observation. `x-forwarded-for` is NOT stripped: a
// client can set it to any value and the origin will read it back. Anything
// that records or acts on `x-forwarded-for` is therefore recording an
// unverified, client-chosen string.
//
// WHAT IS TRUSTWORTHY
// Supabase Edge Functions are fronted by Cloudflare, which strips a
// client-supplied `cf-connecting-ip` and substitutes the address it actually
// observed. Measured against the live project:
//
//   cf-connecting-ip: 203.0.113.99  -> 403 (Cloudflare error 1000)
//   x-forwarded-for:  203.0.113.99  -> passes through
//   cf-ray / cf-ipcountry / true-client-ip -> pass through
//   x-real-ip                               -> passes through
//
// Cloudflare refuses exactly one of these from a client, and it is the one that
// carries the real client address. That is the whole basis for trusting it.
//
// WHAT IS NOT TRUSTWORTHY, AND WHAT THIS MODULE DOES NOT CLAIM
// `cf-ray` is present on Cloudflare-fronted responses, but it is also
// client-settable (measured: it passes through), so its presence proves nothing
// about provenance. It is therefore NOT used as a hard gate here: gating on a
// forgeable value adds no security against an attacker who can set both headers,
// while risking false negatives on legitimate traffic. It is reported only as
// corroboration.
//
// RESIDUAL RISK, STATED PLAINLY
// The guarantee rests entirely on Cloudflare being the front door and replacing
// `cf-connecting-ip`. If the origin were reachable while bypassing Cloudflare,
// a direct caller could set `cf-connecting-ip` themselves and this module would
// trust it. That is mitigated at the network layer (the origin is only
// addressable through Cloudflare), not by anything in this file. Treat the
// address as verified *given* that the request arrived via the proxy.
//
// CALLER CONTRACT
// Callers must handle `verified: false` explicitly. There is no safe default:
// for an audit field, recording null is correct; for a rate limit, the caller
// must choose fail-open or fail-closed deliberately. This module never silently
// substitutes a guess.

export type ClientIpSource = 'cloudflare' | 'unverified'

export interface TrustedClientIp {
  /** The verified client address, or null when it cannot be trusted. */
  ip: string | null
  /** 'cloudflare' when a proxy-supplied address was present and well-formed. */
  source: ClientIpSource
  /** True only when `ip` is a verified, well-formed public address. */
  verified: boolean
  /** Corroboration only — `cf-ray` is client-settable, so this is not a gate. */
  pathCorroborated: boolean
}

const UNVERIFIED: TrustedClientIp = {
  ip: null,
  source: 'unverified',
  verified: false,
  pathCorroborated: false,
}

/** IPv4: four decimal octets, no leading zeros, each 0-255. */
function isIpv4(value: string): boolean {
  const parts = value.split('.')
  if (parts.length !== 4) return false
  for (const part of parts) {
    if (!/^\d{1,3}$/.test(part)) return false
    if (part.length > 1 && part.startsWith('0')) return false
    if (Number(part) > 255) return false
  }
  return true
}

/** IPv6 including compressed forms. Pragmatic but not permissive. */
function isIpv6(value: string): boolean {
  if (!value.includes(':')) return false
  // At most one "::" elision.
  if ((value.match(/::/g) ?? []).length > 1) return false
  const [head, tail] = value.split('::')
  const groups = (part: string) => (part ? part.split(':') : [])
  const headGroups = groups(head ?? '')
  const tailGroups = tail ? groups(tail) : []
  const all = [...headGroups, ...tailGroups]
  // A trailing IPv4-mapped group is legal (e.g. ::ffff:203.0.113.7).
  let hexGroups = all
  const last = all[all.length - 1]
  if (last && last.includes('.')) {
    if (!isIpv4(last)) return false
    hexGroups = all.slice(0, -1)
  }
  for (const group of hexGroups) {
    if (!/^[0-9a-fA-F]{1,4}$/.test(group)) return false
  }
  const total = hexGroups.length + (last && last.includes('.') ? 2 : 0)
  // Without "::" the address must be exactly 8 groups; with it, fewer.
  return value.includes('::') ? total < 8 : total === 8
}

/**
 * RFC 1918 / loopback / link-local / CGNAT / documentation ranges.
 * Cloudflare's client address is by definition a public routable address, so a
 * value in these ranges cannot be a real observed client and is treated as
 * unverified rather than recorded as fact.
 */
function isNonPublic(value: string): boolean {
  if (isIpv4(value)) {
    const [a, b] = value.split('.').map(Number)
    if (a === 10 || a === 127 || a === 0) return true
    if (a === 172 && b >= 16 && b <= 31) return true
    if (a === 192 && b === 168) return true
    if (a === 169 && b === 254) return true
    if (a === 100 && b >= 64 && b <= 127) return true
    if (a === 192 && b === 0) return true
    if (a >= 224) return true
    return false
  }
  const lower = value.toLowerCase()
  if (lower === '::1' || lower === '::') return true
  if (lower.startsWith('fe80')) return true
  if (lower.startsWith('fc') || lower.startsWith('fd')) return true
  return false
}

/**
 * Corroboration signal. `cf-ray` is present on Cloudflare-fronted requests but
 * is also client-settable, so this is reported and never gated on.
 */
export function isPathCorroborated(headers: Headers): boolean {
  const ray = headers.get('cf-ray')?.trim()
  return !!ray && ray.length <= 64 && !ray.includes(',')
}

/**
 * Resolve the client IP from a request, trusting only the Cloudflare-provided
 * address. Never falls back to a client-supplied forwarding header.
 */
export function resolveClientIp(headers: Headers): TrustedClientIp {
  const raw = headers.get('cf-connecting-ip')?.trim()
  const pathCorroborated = isPathCorroborated(headers)
  if (!raw) return UNVERIFIED
  // A single address only. A list means the header was not normalised by the
  // proxy, so the value cannot be treated as one observed client.
  if (raw.length > 45 || raw.includes(',') || /\s/.test(raw)) return UNVERIFIED
  if (!isIpv4(raw) && !isIpv6(raw)) return UNVERIFIED
  if (isNonPublic(raw)) return UNVERIFIED
  return { ip: raw, source: 'cloudflare', verified: true, pathCorroborated }
}

/**
 * Stable, non-reversible fingerprint of the verified client IP.
 * Returns null when no verified IP is available — callers must not substitute
 * an unverified value, which would let a spoofed header mint a fresh key.
 */
export async function verifiedClientFingerprint(
  headers: Headers,
  namespace = 'avenize:client-ip-v1:',
): Promise<string | null> {
  const { ip, verified } = resolveClientIp(headers)
  if (!verified || !ip) return null
  const digest = new Uint8Array(
    await crypto.subtle.digest('SHA-256', new TextEncoder().encode(namespace + ip)),
  )
  return Array.from(digest, (b) => b.toString(16).padStart(2, '0')).join('')
}
