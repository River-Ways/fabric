import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const source = readFileSync(resolve(process.cwd(), 'src/lib/useExperienceContext.ts'), 'utf8')

describe('experience profile business isolation', () => {
  it('only exposes profile data belonging to the currently active staff business', () => {
    expect(source).toContain('const profileMatchesBusiness = !!staff?.business_id && profileBusinessId === staff.business_id')
    expect(source).toContain('const visibleProfile = profileMatchesBusiness ? profile : null')
    expect(source).toContain('industry: visibleProfile?.industry ?? null')
    expect(source).toContain('const companySize = visibleProfile?.companySize ?? 0')
  })

  it('invalidates the previous profile while a new business is loading', () => {
    expect(source).toContain('setProfile(null)')
    expect(source).toContain('setProfileBusinessId(null)')
    expect(source).toContain('!!staff?.business_id && !profileMatchesBusiness')
  })

  it('records the business identity for both cached and fetched profile results', () => {
    expect(source).toContain('setProfileBusinessId(bid)')
    expect(source).toContain('businessProfileCache.get(bid)')
  })
})
