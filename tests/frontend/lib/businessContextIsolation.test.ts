import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const source = readFileSync(resolve(process.cwd(), 'src/lib/BusinessContext.tsx'), 'utf8')

describe('active business account isolation', () => {
  it('hides the previous account business list until the new account resolves', () => {
    expect(source).toContain('const identityResolved = !!userId && loadedUserId === userId')
    expect(source).toContain('const visibleBusinesses = identityResolved ? accessible : []')
    expect(source).toContain('loading: loading || !identityResolved')
  })

  it('clears previous business state at the beginning of every identity load', () => {
    expect(source).toContain('setLoadedUserId(null)')
    expect(source).toContain('setAccessible([])')
    expect(source).toContain('setActiveBusinessId(defaultBid)')
  })

  it('ignores an accessible-business response from a previous account', () => {
    expect(source).toContain('const requestId = ++requestRef.current')
    expect(source).toContain('requestId !== requestRef.current')
    expect(source).toContain('currentUserIdRef.current !== userId')
  })

  it('prevents switching business before the current identity is resolved', () => {
    expect(source).toContain('loadedUserId !== userId')
  })
})
