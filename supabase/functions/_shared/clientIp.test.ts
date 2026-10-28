// Trusted client IP resolution.
//
// The property under test is narrow and important: a client-supplied forwarding
// header must never be treated as verified client-IP evidence, and the
// Cloudflare-provided address must be rejected when it is malformed or cannot
// be a real observed public client.

import { assertEquals } from 'https://deno.land/std@0.168.0/testing/asserts.ts'
import {
  isPathCorroborated,
  resolveClientIp,
  verifiedClientFingerprint,
} from './clientIp.ts'

function headers(init: Record<string, string> = {}): Headers {
  const h = new Headers()
  for (const [k, v] of Object.entries(init)) h.set(k, v)
  return h
}

const PUBLIC_V4 = '203.0.113.7'
const PUBLIC_V4_B = '198.51.100.20'
const PUBLIC_V6 = '2001:db8::1'

Deno.test('accepts a Cloudflare-provided public IPv4', () => {
  const r = resolveClientIp(headers({ 'cf-connecting-ip': PUBLIC_V4 }))
  assertEquals(r.verified, true)
  assertEquals(r.ip, PUBLIC_V4)
  assertEquals(r.source, 'cloudflare')
})

Deno.test('accepts a Cloudflare-provided public IPv6', () => {
  const r = resolveClientIp(headers({ 'cf-connecting-ip': PUBLIC_V6 }))
  assertEquals(r.verified, true)
  assertEquals(r.ip, PUBLIC_V6)
})

// --- the core security property -------------------------------------------

Deno.test('REJECTS x-forwarded-for as client IP evidence', () => {
  const r = resolveClientIp(headers({ 'x-forwarded-for': PUBLIC_V4 }))
  assertEquals(r.verified, false)
  assertEquals(r.ip, null)
  assertEquals(r.source, 'unverified')
})

Deno.test('REJECTS x-real-ip as client IP evidence', () => {
  const r = resolveClientIp(headers({ 'x-real-ip': PUBLIC_V4 }))
  assertEquals(r.verified, false)
  assertEquals(r.ip, null)
})

Deno.test('REJECTS true-client-ip as client IP evidence', () => {
  const r = resolveClientIp(headers({ 'true-client-ip': PUBLIC_V4 }))
  assertEquals(r.verified, false)
  assertEquals(r.ip, null)
})

Deno.test('a spoofed forwarding header cannot override a verified address', () => {
  // The attacker controls x-forwarded-for; Cloudflare owns cf-connecting-ip.
  const r = resolveClientIp(
    headers({ 'cf-connecting-ip': PUBLIC_V4, 'x-forwarded-for': PUBLIC_V4_B }),
  )
  assertEquals(r.verified, true)
  assertEquals(r.ip, PUBLIC_V4, 'must report the proxy address, not the client-supplied one')
})

Deno.test('no headers at all -> unverified, never a guess', () => {
  const r = resolveClientIp(headers())
  assertEquals(r.verified, false)
  assertEquals(r.ip, null)
})

// --- malformed proxy values ------------------------------------------------

Deno.test('REJECTS a comma-separated list (header not normalised)', () => {
  const r = resolveClientIp(
    headers({ 'cf-connecting-ip': `${PUBLIC_V4}, ${PUBLIC_V4_B}` }),
  )
  assertEquals(r.verified, false)
})

Deno.test('REJECTS whitespace inside the value', () => {
  assertEquals(resolveClientIp(headers({ 'cf-connecting-ip': '203.0.113. 7' })).verified, false)
})

Deno.test('REJECTS an over-long value', () => {
  assertEquals(resolveClientIp(headers({ 'cf-connecting-ip': '9'.repeat(64) })).verified, false)
})

Deno.test('REJECTS arbitrary non-address strings', () => {
  for (const bad of ['not-an-ip', 'localhost', '999.1.1.1', '1.2.3', '::gggg']) {
    assertEquals(
      resolveClientIp(headers({ 'cf-connecting-ip': bad })).verified,
      false,
      `${bad} must not verify`,
    )
  }
})

Deno.test('REJECTS leading-zero octets (ambiguous encoding)', () => {
  assertEquals(resolveClientIp(headers({ 'cf-connecting-ip': '010.0.0.1' })).verified, false)
})

Deno.test('REJECTS octets above 255', () => {
  assertEquals(resolveClientIp(headers({ 'cf-connecting-ip': '256.0.0.1' })).verified, false)
})

// --- private / non-routable ranges cannot be an observed public client ------

Deno.test('REJECTS private, loopback, link-local and CGNAT ranges', () => {
  for (const priv of [
    '10.0.0.1',
    '127.0.0.1',
    '192.168.1.1',
    '172.16.0.1',
    '172.31.255.255',
    '169.254.1.1',
    '100.64.0.1',
    '0.0.0.0',
    '224.0.0.1',
    '::1',
    'fe80::1',
    'fd00::1',
  ]) {
    assertEquals(
      resolveClientIp(headers({ 'cf-connecting-ip': priv })).verified,
      false,
      `${priv} must not be recorded as a verified public client`,
    )
  }
})

Deno.test('accepts a public address just outside the private ranges', () => {
  for (const pub of ['172.15.0.1', '172.32.0.1', '11.0.0.1', '100.63.0.1', '100.128.0.1']) {
    assertEquals(
      resolveClientIp(headers({ 'cf-connecting-ip': pub })).verified,
      true,
      `${pub} is public and must verify`,
    )
  }
})

// --- path corroboration is reported, never gated ---------------------------

Deno.test('cf-ray is reported as corroboration only', () => {
  const withRay = resolveClientIp(
    headers({ 'cf-connecting-ip': PUBLIC_V4, 'cf-ray': 'a5155fde0aaf1106-ORD' }),
  )
  assertEquals(withRay.verified, true)
  assertEquals(withRay.pathCorroborated, true)

  // Absent cf-ray must NOT block a verified address: cf-ray is client-settable,
  // so gating on it would add no security while risking false negatives.
  const noRay = resolveClientIp(headers({ 'cf-connecting-ip': PUBLIC_V4 }))
  assertEquals(noRay.verified, true, 'a missing cf-ray must not invalidate the address')
  assertEquals(noRay.pathCorroborated, false)
})

Deno.test('isPathCorroborated rejects a list-shaped cf-ray', () => {
  assertEquals(isPathCorroborated(headers({ 'cf-ray': 'a,b' })), false)
  assertEquals(isPathCorroborated(headers({})), false)
})

// --- fingerprint -----------------------------------------------------------

Deno.test('fingerprint is stable, namespaced and never the raw IP', async () => {
  const a = await verifiedClientFingerprint(headers({ 'cf-connecting-ip': PUBLIC_V4 }))
  const b = await verifiedClientFingerprint(headers({ 'cf-connecting-ip': PUBLIC_V4 }))
  assertEquals(a, b)
  assertEquals(a?.length, 64)
  assertEquals(a?.includes('203'), false, 'must not leak the address')
  assertEquals(/^[0-9a-f]{64}$/.test(a ?? ''), true)
})

Deno.test('different addresses produce different fingerprints', async () => {
  const a = await verifiedClientFingerprint(headers({ 'cf-connecting-ip': PUBLIC_V4 }))
  const b = await verifiedClientFingerprint(headers({ 'cf-connecting-ip': PUBLIC_V4_B }))
  assertEquals(a === b, false)
})

Deno.test('fingerprint returns null when the IP is not verified', async () => {
  assertEquals(await verifiedClientFingerprint(headers({ 'x-forwarded-for': PUBLIC_V4 })), null)
  assertEquals(await verifiedClientFingerprint(headers()), null)
  assertEquals(
    await verifiedClientFingerprint(headers({ 'cf-connecting-ip': '10.0.0.1' })),
    null,
  )
})

Deno.test('fingerprint namespaces are domain-separated', async () => {
  const a = await verifiedClientFingerprint(headers({ 'cf-connecting-ip': PUBLIC_V4 }), 'ns-a:')
  const b = await verifiedClientFingerprint(headers({ 'cf-connecting-ip': PUBLIC_V4 }), 'ns-b:')
  assertEquals(a === b, false, 'the same IP under two namespaces must not collide')
})
