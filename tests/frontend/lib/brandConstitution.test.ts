import { describe, it, expect } from 'vitest'
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const ROOT = resolve(__dirname, '../../..')
const CANONICAL_LINE = 'The Avenue for Business'

/**
 * Locks the brand-constitution release gate (scripts/check_brand_constitution.py).
 *
 * The defect these tests exist for: index.html shipped only the lower-case
 * keywords meta ("the avenue for business") and never the canonical capitalised
 * brand line, so the Avenize Brand Constitution workflow failed at
 * "Enforce Avenize Brand Constitution" on every branch.
 */
describe('brand constitution gate', () => {
  it('index.html exposes the canonical brand line in public metadata', () => {
    const html = readFileSync(resolve(ROOT, 'index.html'), 'utf8')
    expect(html).toContain(CANONICAL_LINE)
  })

  it('index.html retains Business Operating System as the descriptive category', () => {
    const html = readFileSync(resolve(ROOT, 'index.html'), 'utf8')
    expect(html).toContain('The Business Operating System')
  })

  it('the brand-constitution checker still enforces the canonical line', () => {
    // Anti-weakening guard: a future change must not make the gate pass by
    // deleting the assertion it is meant to enforce.
    const checker = readFileSync(resolve(ROOT, 'scripts/check_brand_constitution.py'), 'utf8')
    expect(checker).toContain(CANONICAL_LINE)
    expect(checker).toContain('index.html must expose the canonical brand line')
  })

  it('scripts/check_brand_constitution.py exits 0', () => {
    const out = execFileSync('python3', ['scripts/check_brand_constitution.py'], {
      cwd: ROOT,
      encoding: 'utf8',
      timeout: 60_000,
    })
    expect(out).toContain('PASS: Avenize Brand Constitution is enforced.')
  }, 90_000)
})
