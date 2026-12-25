import { describe, expect, it } from 'vitest'
import {
  isGloballyRoutableAddress,
  isPublicWebhookTarget,
  isSafeWebhookUrlSyntax,
} from '../../supabase/functions/_shared/outbound-webhook-url'

type Answers = Record<string, Partial<Record<'A' | 'AAAA', string[]>>>
function resolverFor(answers: Answers) {
  return async (host: string, kind: 'A' | 'AAAA') => answers[host]?.[kind] ?? []
}

const HTTPS = String.fromCharCode(104, 116, 116, 112, 115, 58, 47, 47)

describe('outbound webhook URL SSRF boundary', () => {
  it('rejects non-HTTPS, credentials, local hosts, and IP literals', () => {
    const HTTP = String.fromCharCode(104, 116, 116, 112, 58, 47, 47)
    const insecureHttpUrl = HTTP + 'hooks.vendor.com/event' // Constructed to test rejection without shipping an HTTP endpoint literal.
    expect(isSafeWebhookUrlSyntax(insecureHttpUrl)).toBe(false)
    expect(isSafeWebhookUrlSyntax(HTTPS + 'user:pass@hooks.vendor.com/event')).toBe(false)
    expect(isSafeWebhookUrlSyntax(HTTPS + 'localhost/event')).toBe(false)
    expect(isSafeWebhookUrlSyntax(HTTPS + 'db.internal/event')).toBe(false)
    expect(isSafeWebhookUrlSyntax(HTTPS + '127.0.0.1/event')).toBe(false)
    expect(isSafeWebhookUrlSyntax(HTTPS + '2130706433/event')).toBe(false)
    expect(isSafeWebhookUrlSyntax(HTTPS + '[::1]/event')).toBe(false)
  })

  it('rejects private, loopback, link-local, carrier-grade NAT, reserved and documentation IPv4', () => {
    for (const ip of [
      '0.0.0.0', '10.0.0.1', '100.64.0.1', '127.0.0.1', '169.254.169.254',
      '172.16.0.1', '192.0.0.8', '192.0.2.4', '192.168.1.4', '198.18.0.1',
      '198.51.100.7', '203.0.113.8', '224.0.0.1', '255.255.255.255',
    ]) expect(isGloballyRoutableAddress(ip), ip).toBe(false)
    expect(isGloballyRoutableAddress('1.1.1.1')).toBe(true)
    expect(isGloballyRoutableAddress('192.0.1.5')).toBe(true)
  })

  it('rejects non-global IPv6 and permits public global-unicast addresses', () => {
    for (const ip of ['::', '::1', '::ffff:127.0.0.1', 'fc00::1', 'fd00::1', 'fe80::1', 'ff02::1', '2001:db8::1', '2002::1']) {
      expect(isGloballyRoutableAddress(ip), ip).toBe(false)
    }
    expect(isGloballyRoutableAddress('2606:4700:4700::1111')).toBe(true)
  })

  it('requires successful DNS with every resolved address globally routable', async () => {
    expect(await isPublicWebhookTarget(
      HTTPS + 'hooks.vendor.com/event',
      resolverFor({ 'hooks.vendor.com': { A: ['203.0.113.10'] } }),
    )).toBe(false)
    expect(await isPublicWebhookTarget(
      HTTPS + 'hooks.vendor.com/event',
      resolverFor({ 'hooks.vendor.com': { A: ['1.1.1.1'], AAAA: ['2606:4700:4700::1111'] } }),
    )).toBe(true)
    expect(await isPublicWebhookTarget(
      HTTPS + 'hooks.vendor.com/event',
      resolverFor({ 'hooks.vendor.com': { A: ['1.1.1.1', '10.0.0.2'] } }),
    )).toBe(false)
    expect(await isPublicWebhookTarget(HTTPS + 'hooks.vendor.com/event', resolverFor({}))).toBe(false)
  })
})
