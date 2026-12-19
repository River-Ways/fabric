import { describe, expect, it } from 'vitest'
import { publishGateProblems, publishingEnvironment } from '../../../scripts/lib/bundle-env.mjs'

const unconfigured = { ok: true, projectUrls: [], sawKey: false, placeholderRefs: 1 }
const configured = {
  ok: true,
  projectUrls: ['https://abcdefghijklmnopqrst.supabase.co'],
  sawKey: true,
  placeholderRefs: 0,
}

describe('published bundle gate', () => {
  it('detects the Cloudflare publishing environments', () => {
    expect(publishingEnvironment({ WORKERS_CI: '1' })).toBe('WORKERS_CI')
    expect(publishingEnvironment({ CF_PAGES: '1' })).toBe('CF_PAGES')
    expect(publishingEnvironment({ GITHUB_ACTIONS: 'true' })).toBeNull()
    expect(publishingEnvironment({})).toBeNull()
  })

  it('treats an explicit PUBLISHING flag as authoritative', () => {
    // The release build command sets this, so enforcement cannot disappear just
    // because a publisher omitted its own environment variables.
    expect(publishingEnvironment({ PUBLISHING: '1' })).toBe('PUBLISHING')
    expect(publishingEnvironment({ PUBLISHING: '1', GITHUB_ACTIONS: 'true' })).toBe('PUBLISHING')
  })

  it('refuses an unconfigured artifact when only the explicit flag is set', () => {
    const { publisher, problems } = publishGateProblems(unconfigured, { PUBLISHING: '1' })
    expect(publisher).toBe('PUBLISHING')
    expect(problems.length).toBeGreaterThan(0)
  })

  it('does not gate an ordinary build without credentials', () => {
    expect(publishGateProblems(unconfigured, {}).problems).toEqual([])
  })

  it('refuses an unconfigured artifact in a publishing environment', () => {
    const { publisher, problems } = publishGateProblems(unconfigured, { WORKERS_CI: '1' })
    expect(publisher).toBe('WORKERS_CI')
    expect(problems.length).toBeGreaterThan(0)
    expect(problems.join(' ')).toContain('placeholder.supabase.co')
  })

  it('accepts a configured artifact in a publishing environment', () => {
    expect(publishGateProblems(configured, { CF_PAGES: '1' }).problems).toEqual([])
  })

  it('refuses an artifact that cannot be inspected', () => {
    const { problems } = publishGateProblems({ ok: false, reason: 'missing:dist/assets' }, { WORKERS_CI: '1' })
    expect(problems).toHaveLength(1)
    expect(problems[0]).toContain('missing:dist/assets')
  })
})
