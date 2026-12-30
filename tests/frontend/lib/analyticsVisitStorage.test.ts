import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const source = readFileSync(resolve(process.cwd(), 'src/lib/eventTracker.ts'), 'utf8')

describe('anonymous analytics visit storage', () => {
  it('stores a tab-scoped visit identifier rather than an authentication session secret', () => {
    expect(source).toContain('private visitId: string | null = null')
    expect(source).toContain('avenize_analytics_visit_id')
    expect(source).toContain('generateVisitId')
    expect(source).toContain("sessionStorage.setItem('avenize_analytics_visit_id', this.visitId)")
    expect(source).toContain("sessionStorage.getItem('avenize_analytics_visit_id')")
    expect(source).toContain('return `visit_${Date.now()}_${Math.random().toString(36).substr(2, 9)}`')
    expect(source).not.toContain('avenize_session_id')
  })
})
