import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const source = readFileSync(resolve(process.cwd(), 'src/lib/AuthContext.tsx'), 'utf8')

describe('authentication identity transition isolation', () => {
  it('invalidates pending staff reads immediately when the user changes', () => {
    expect(source).toContain('authGenerationRef.current += 1')
    expect(source).toContain('fetchIdRef.current += 1')
    expect(source).toContain('if (nextId !== sessionUserIdRef.current)')
    expect(source.indexOf('fetchIdRef.current += 1')).toBeLessThan(source.indexOf('setStaff(null)'))
  })

  it('prevents a delayed initial session restore from overriding a newer auth event', () => {
    expect(source).toContain('generationAtStart !== authGenerationRef.current')
    expect(source).toContain('authGenerationRef.current += 1')
  })

  it('clears the prior membership before resolving the new identity', () => {
    expect(source).toContain('setStaff(null)')
    expect(source).toContain('setStaffChecked(!nextId)')
    expect(source).toContain('sessionUserIdRef.current = nextId')
  })
})
