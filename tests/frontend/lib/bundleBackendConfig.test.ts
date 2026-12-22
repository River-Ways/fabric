import { describe, it, expect } from 'vitest'
import { bundleProblems, inspectSources, PLACEHOLDER } from '../../../scripts/lib/bundle-env.mjs'

/**
 * Production served a healthy-looking shell whose bundle embedded
 * placeholder.supabase.co for an unknown length of time (measured 2026-12-22).
 * Every route answered, so no reachability probe noticed; every sign-in failed.
 *
 * `inspectSources` is the text-level detector both the artifact check and the
 * live check use. The live check exists because a deployment can be published by
 * a path that never ran the artifact check.
 */
const configured = [
  { name: 'index.js', code: 'const u="https://abcdefghijklmnopqrst.supabase.co"' },
  { name: 'supabase.js', code: 'const k="sb_publishable_AbCdEfGhIjKlMn"' },
]

const placeholderOnly = [
  { name: 'supabase.js', code: `createClient("https://${PLACEHOLDER}", "placeholder-anon-key")` },
]

describe('bundle backend configuration detection', () => {
  it('accepts a bundle carrying a project URL and a publishable key', () => {
    const observed = inspectSources(configured)
    expect(observed.projectUrls).toEqual(['https://abcdefghijklmnopqrst.supabase.co'])
    expect(observed.sawKey).toBe(true)
    expect(observed.placeholderRefs).toBe(0)
    expect(bundleProblems(observed)).toEqual([])
  })

  it('rejects the placeholder fallback that production was serving', () => {
    const observed = inspectSources(placeholderOnly)
    expect(observed.placeholderRefs).toBe(1)
    const problems = bundleProblems(observed)
    expect(problems.length).toBeGreaterThan(0)
    expect(problems.join(' ')).toContain('VITE_SUPABASE_URL')
  })

  it('reports a URL without a key, and a key without a URL', () => {
    expect(bundleProblems(inspectSources([configured[0]])).join(' ')).toContain('VITE_SUPABASE_ANON_KEY')
    expect(bundleProblems(inspectSources([configured[1]])).join(' ')).toContain('VITE_SUPABASE_URL')
  })

  it('rejects a bundle embedding two different projects', () => {
    const two = [...configured, { name: 'x.js', code: 'const v="https://zzzzzzzzzzzzzzzzzzzz.supabase.co"' }]
    expect(bundleProblems(inspectSources(two)).join(' ')).toContain('multiple Supabase project URLs')
  })

  it('does not mistake the placeholder for a configured project', () => {
    const observed = inspectSources(placeholderOnly)
    expect(observed.projectUrls).toEqual([])
    expect(observed.sawKey).toBe(false)
  })
})
