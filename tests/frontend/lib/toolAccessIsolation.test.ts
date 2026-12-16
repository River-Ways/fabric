import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const source = readFileSync(resolve(process.cwd(), 'src/lib/useToolAccess.ts'), 'utf8')

describe('tool access identity and entitlement isolation', () => {
  it('hides access results until they are resolved for the current staff, business and tool', () => {
    expect(source).toContain('const scopeKey = staff ? `${staff.id}:${staff.business_id}:${staff.role}:${tool}` : \'\'')
    expect(source).toContain('resolvedScope === scopeKey && hasAccess')
    expect(source).toContain('resolvedScope !== scopeKey')
  })

  it('invalidates pending access checks when identity or tool changes', () => {
    expect(source).toContain('const requestId = ++requestRef.current')
    expect(source).toContain('requestId !== requestRef.current')
    expect(source).toContain('return () => { requestRef.current += 1 }')
  })

  it('fails closed when plan entitlements cannot be verified', () => {
    expect(source).toContain('if (entitlementError) throw entitlementError')
    expect(source).toContain('setHasAccess(false)')
    expect(source).toContain("setError('Failed to verify tool access')")
    expect(source).not.toContain('setHasAccess(true)\n      setError(\'Failed to check tool access\')')
  })

  it('fails closed when functional role assignments cannot be read', () => {
    expect(source).toContain("setError('Functional role access could not be verified')")
    expect(source).toContain('// Role assignment could not be verified: expose no tools until the')
    expect(source).toContain('setTools([])')
  })

  it('hides the previous accessible tool list while a new staff identity resolves', () => {
    expect(source).toContain('const current = !!staff && resolvedScope === scopeKey')
    expect(source).toContain('return { tools: current ? tools : [], loading: !!staff && (loading || !current) }')
    expect(source).toContain('setTools([])')
  })
})
