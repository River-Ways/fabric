import { describe, it, expect } from 'vitest'
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const ROOT = resolve(__dirname, '../../..')

/**
 * Locks the freshness contract of the supabase/constitution manifests.
 *
 * The defect these tests exist for (issue #864): `supabase.manifests` verified
 * only that the six generated manifests exist and parse, so five manifests that
 * no longer matched scripts/generate_supabase_manifests.py still PASSED the
 * release gate. A hand-edited manifest was indistinguishable from generator
 * output.
 */
describe('supabase constitution manifests must be generator output', () => {
  it('the freshness guard harness passes every controlled failure mode', () => {
    const out = execFileSync('bash', ['scripts/test_supabase_manifest_freshness.sh'], {
      cwd: ROOT,
      encoding: 'utf8',
      timeout: 180_000,
    })
    expect(out).toContain('failed: 0')
    expect(out).not.toMatch(/^FAIL/m)
  }, 240_000)

  it('the gate is wired where a regression would silently disable it', () => {
    const checks = readFileSync(resolve(ROOT, 'scripts/governance/checks.py'), 'utf8')
    expect(checks).toContain('_stale_supabase_manifests')

    const workflow = readFileSync(resolve(ROOT, '.github/workflows/schema-drift.yml'), 'utf8')
    expect(workflow).toContain("'scripts/generate_supabase_manifests.py'")
    expect(workflow).toContain('git status --porcelain -- governance/ supabase/constitution/')
  })
})
