import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const source = readFileSync('src/pages/PersonaHub.tsx', 'utf8')
const profilesTab = source.slice(source.indexOf('function ProfilesTab'), source.indexOf('function NeedsTab'))

describe('persona profile workspace boundary', () => {
  it('clears stale mutation responses after a workspace switch', () => {
    expect(profilesTab).toContain('const activeBusinessRef = useRef(bid ?? null)')
    expect(profilesTab).toContain('if (activeBusinessRef.current !== businessId) return')
  })

  it('scopes profile edits by both record and business', () => {
    expect(profilesTab).toContain(".eq('id', editing.id).eq('business_id', businessId)")
  })

  it('handles profile creation errors before refreshing the view', () => {
    const createStart = profilesTab.indexOf('async function createFor')
    const createEnd = profilesTab.indexOf('async function save', createStart)
    const create = profilesTab.slice(createStart, createEnd)
    expect(create).toContain('if (error)')
    expect(create.indexOf('if (error)')).toBeLessThan(create.indexOf('void load()'))
    expect(create).toContain('business_id: businessId')
  })
})
