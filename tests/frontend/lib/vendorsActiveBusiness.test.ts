import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const source = readFileSync('src/pages/Vendors.tsx', 'utf8')

describe('vendors active workspace scope', () => {
  it('uses the selected business rather than always using the staff home business', () => {
    expect(source).toContain("import { useBusiness } from '../lib/BusinessContext'")
    expect(source).toContain('const bid = activeBusinessId ?? staff?.business_id ?? null')
    expect(source).toContain(".eq('business_id', businessId)")
  })

  it('scopes vendor mutations and rejects stale responses after switching workspaces', () => {
    expect(source).toContain(".eq('id', editing.id).eq('business_id', businessId)")
    expect(source).toContain(".eq('id', v.id).eq('business_id', businessId)")
    expect(source).toContain('activeBusinessRef.current !== businessId')
  })
})
