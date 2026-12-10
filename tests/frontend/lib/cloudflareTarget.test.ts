import { describe, expect, it, vi } from 'vitest'
import { verifyCloudflareTarget } from '../../../scripts/verify-cloudflare-target.mjs'

const accountId = 'account-123'
const apiToken = 'test-token'
const configPath = 'wrangler.jsonc'

function response(result: unknown) {
  return { ok: true, json: async () => ({ success: true, result }) } as Response
}

describe('Cloudflare production target preflight', () => {
  it('accepts both production hosts when their routes point to the configured Worker', async () => {
    const fetchImpl = vi.fn()
      .mockResolvedValueOnce(response([{ id: 'zone-1', name: 'avenize.com', account: { id: accountId } }]))
      .mockResolvedValueOnce(response([
        { pattern: 'avenize.com/*', script: 'avenize' },
        { pattern: 'app.avenize.com/*', script: 'avenize' },
      ]))
      .mockResolvedValueOnce(response([]))

    const result = await verifyCloudflareTarget({ accountId, apiToken, fetchImpl, configPath })
    expect(result.workerName).toBe('avenize')
    expect(result.results.every((item) => item.pass)).toBe(true)
  })

  it('accepts custom-domain attachments for both production hosts', async () => {
    const fetchImpl = vi.fn()
      .mockResolvedValueOnce(response([{ id: 'zone-1', name: 'avenize.com', account: { id: accountId } }]))
      .mockResolvedValueOnce(response([]))
      .mockResolvedValueOnce(response([
        { hostname: 'avenize.com', service: 'avenize', enabled: true },
        { hostname: 'app.avenize.com', service: 'avenize', enabled: true },
      ]))

    const result = await verifyCloudflareTarget({ accountId, apiToken, fetchImpl, configPath })
    expect(result.results.every((item) => item.pass)).toBe(true)
  })

  it('blocks when production routes point to another Worker', async () => {
    const fetchImpl = vi.fn()
      .mockResolvedValueOnce(response([{ id: 'zone-1', name: 'avenize.com', account: { id: accountId } }]))
      .mockResolvedValueOnce(response([
        { pattern: 'avenize.com/*', script: 'fabric' },
        { pattern: 'app.avenize.com/*', script: 'fabric' },
      ]))
      .mockResolvedValueOnce(response([]))

    await expect(verifyCloudflareTarget({ accountId, apiToken, fetchImpl, configPath }))
      .rejects.toThrow(/does not target Worker "avenize"/)
  })

  it('does not let a custom-domain record mask a conflicting route', async () => {
    const fetchImpl = vi.fn()
      .mockResolvedValueOnce(response([{ id: 'zone-1', name: 'avenize.com', account: { id: accountId } }]))
      .mockResolvedValueOnce(response([
        { pattern: 'avenize.com/*', script: 'fabric' },
        { pattern: 'app.avenize.com/*', script: 'avenize' },
      ]))
      .mockResolvedValueOnce(response([
        { hostname: 'avenize.com', service: 'avenize', enabled: true },
      ]))

    await expect(verifyCloudflareTarget({ accountId, apiToken, fetchImpl, configPath }))
      .rejects.toThrow(/avenize\.com: route -> fabric/)
  })

  it('fails closed when production credentials are missing', async () => {
    await expect(verifyCloudflareTarget({ accountId: '', apiToken: '', fetchImpl: vi.fn(), configPath }))
      .rejects.toThrow(/CLOUDFLARE_ACCOUNT_ID and CLOUDFLARE_API_TOKEN are required/)
  })
})
