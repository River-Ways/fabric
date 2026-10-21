import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const source = readFileSync('src/pages/PersonaHub.tsx', 'utf8')
const profilesTab = source.slice(source.indexOf('function ProfilesTab'), source.indexOf('function NeedsTab'))

describe('persona profile workspace boundary', () => {
  it('follows the selected workspace instead of pinning all tabs to the staff default', () => {
    expect(source).toContain("import { useBusiness } from '../lib/BusinessContext'")
    expect(source).toContain('const bid = activeBusinessId ?? staff?.business_id ?? null')
    expect(source).toContain('<ProfilesTab bid={bid ?? undefined} />')
    expect(source).not.toContain('<ProfilesTab bid={staff?.business_id} />')
  })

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

const needsTab = source.slice(source.indexOf('function NeedsTab'), source.indexOf('function JourneysTab'))
const journeysTab = source.slice(source.indexOf('function JourneysTab'), source.indexOf('function DiscoveryTab'))
const discoveryTab = source.slice(source.indexOf('function DiscoveryTab'), source.indexOf('function LoadFailure'))

describe('persona read workspace identity', () => {
  it.each([
    ['need signals', needsTab],
    ['journey maps', journeysTab],
    ['discovery iterations', discoveryTab],
  ])('%s ignores stale data, errors, and loading completions', (_name, tab) => {
    expect(tab).toContain('const activeBusinessRef = useRef(bid ?? null)')
    expect(tab).toContain('activeBusinessRef.current = bid ?? null')
    expect(tab).toContain('activeBusinessRef.current === businessId')
    expect(tab).toMatch(/if \(request === requestId.current && activeBusinessRef.current === businessId\) set/)
    expect(tab).toContain('activeBusinessRef.current !== businessId')
  })
})
