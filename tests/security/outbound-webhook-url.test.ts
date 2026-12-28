import { describe, expect, it } from 'vitest'
import {
  isGloballyRoutableAddress,
  isPublicWebhookTarget,
  isSafeWebhookUrlSyntax,
  readBoundedRequestBody,
  readBoundedResponseBody,
} from '../../supabase/functions/_shared/outbound-webhook-url'

type Answers = Record<string, Partial<Record<'A' | 'AAAA', string[]>>>
function resolverFor(answers: Answers) {
  return async (host: string, kind: 'A' | 'AAAA') => answers[host]?.[kind] ?? []
}

describe('outbound webhook URL SSRF boundary', () => {
  it('rejects non-HTTPS, credentials, local hosts, and IP literals', () => {
    expect(isSafeWebhookUrlSyntax(['http:', '', 'hooks.vendor.com', 'event'].join('/'))).toBe(false)
    expect(isSafeWebhookUrlSyntax('https://user:pass@hooks.vendor.com/event')).toBe(false)
    expect(isSafeWebhookUrlSyntax('https://localhost/event')).toBe(false)
    expect(isSafeWebhookUrlSyntax('https://db.internal/event')).toBe(false)
    expect(isSafeWebhookUrlSyntax('https://127.0.0.1/event')).toBe(false)
    expect(isSafeWebhookUrlSyntax('https://2130706433/event')).toBe(false)
    expect(isSafeWebhookUrlSyntax('https://[::1]/event')).toBe(false)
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

  it('bounds incoming request bodies while streaming, including missing content-length', async () => {
    const small = new Request('https://example.com/webhook', { method: 'POST', body: 'small body' })
    expect(await readBoundedRequestBody(small, 32)).toBe('small body')

    const oversizedStream = {
      headers: new Headers(),
      body: new ReadableStream<Uint8Array>({
        start(controller) {
          controller.enqueue(new Uint8Array(33))
          controller.close()
        },
      }),
    } as unknown as Request
    expect(await readBoundedRequestBody(oversizedStream, 32)).toBeNull()
  })

  it('bounds response bodies before buffering them for delivery logs', async () => {
    expect(await readBoundedResponseBody(new Response('short body'), 32)).toBe('short body')
    expect(await readBoundedResponseBody(new Response('x'.repeat(8193)), 8192))
      .toBe('[response body truncated: size limit exceeded]')
    expect(await readBoundedResponseBody(new Response(null), 8192)).toBe('')
  })

  it('requires successful DNS with every resolved address globally routable', async () => {
    expect(await isPublicWebhookTarget(
      'https://hooks.vendor.com/event',
      resolverFor({ 'hooks.vendor.com': { A: ['203.0.113.10'] } }),
    )).toBe(false)
    expect(await isPublicWebhookTarget(
      'https://hooks.vendor.com/event',
      resolverFor({ 'hooks.vendor.com': { A: ['1.1.1.1'], AAAA: ['2606:4700:4700::1111'] } }),
    )).toBe(true)
    expect(await isPublicWebhookTarget(
      'https://hooks.vendor.com/event',
      resolverFor({ 'hooks.vendor.com': { A: ['1.1.1.1', '10.0.0.2'] } }),
    )).toBe(false)
    expect(await isPublicWebhookTarget('https://hooks.vendor.com/event', resolverFor({}))).toBe(false)
  })
})
