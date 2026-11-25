import { beforeEach, describe, expect, it, vi } from 'vitest'
const rpc = vi.hoisted(() => vi.fn())
vi.mock('./supabase', () => ({ supabase: { rpc } }))
import { globalSearch } from './riverwaysActivity'
const valid = { authorized: true, users: [], organizations: [], events: [], incidents: [], rpcs: [] }
describe('platform search reliability', () => {
  beforeEach(() => rpc.mockReset())
  it('returns validated search data', async () => {
    rpc.mockResolvedValue({ data: valid, error: null })
    await expect(globalSearch('Example')).resolves.toEqual(valid)
  })
  it('propagates server failures', async () => {
    const err = new Error('Search unavailable')
    rpc.mockResolvedValue({ data: null, error: err })
    await expect(globalSearch('Example')).rejects.toBe(err)
  })
  it.each([null, { authorized: false }, { ...valid, organizations: null }])(
    'rejects incomplete or unauthorized results', async (data) => {
      rpc.mockResolvedValue({ data, error: null })
      await expect(globalSearch('Example')).rejects.toThrow('unavailable')
    }
  )
})
