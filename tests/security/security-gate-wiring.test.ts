import { describe, expect, it, beforeAll, afterAll } from 'vitest'
import { execFileSync } from 'node:child_process'
import { mkdtempSync, mkdirSync, writeFileSync, rmSync, cpSync, readFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'

const ROOT = resolve(__dirname, '../..')
const SCRIPT = join(ROOT, 'scripts/check_security_gate_wiring.mjs')

/**
 * Locks the "a gate that does not run is not a gate" contract for
 * scripts/security/.
 *
 * The defect this exists for: a security script committed but never invoked
 * enforces nothing while looking like coverage. A live example was found and
 * removed — an orphan recommendation-RPC checker that read a superseded
 * migration, produced a false REQUIRES_HARDENING verdict, and always exited 0.
 */
describe('security gate wiring', () => {
  let fixture: string

  beforeAll(() => {
    // Minimal repo shape: the classifier must not depend on the real tree.
    fixture = mkdtempSync(join(tmpdir(), 'gate-wiring-'))
    mkdirSync(join(fixture, 'scripts/security'), { recursive: true })
    mkdirSync(join(fixture, '.github/workflows'), { recursive: true })
    writeFileSync(join(fixture, 'package.json'), JSON.stringify({ scripts: { 'security:all': 'node scripts/security/wired-gate.mjs' } }))
    writeFileSync(join(fixture, 'scripts/verify-local-ci.sh'), 'run_gate "x" "x" node scripts/security/other-gate.mjs\n')
    writeFileSync(join(fixture, '.github/workflows/ci.yml'), 'run: node scripts/security/wf-gate.mjs\n')
    writeFileSync(join(fixture, 'scripts/security/wired-gate.mjs'), 'process.exit(0)\n')
    writeFileSync(join(fixture, 'scripts/security/other-gate.mjs'), 'process.exit(0)\n')
    writeFileSync(join(fixture, 'scripts/security/wf-gate.mjs'), 'process.exit(0)\n')
    // helper: imported by a sibling script
    writeFileSync(join(fixture, 'scripts/security/helper-module.mjs'), 'export const x = 1\n')
    writeFileSync(join(fixture, 'scripts/consumer.mjs'), "import { x } from './security/helper-module.mjs'\nconsole.log(x)\n")
  })

  afterAll(() => {
    rmSync(fixture, { recursive: true, force: true })
  })

  it('the real repository has no orphan security gate', () => {
    const out = execFileSync('node', [SCRIPT, '--json'], { cwd: ROOT, encoding: 'utf8' })
    const parsed = JSON.parse(out)
    expect(parsed.failing).toEqual([])
    expect(parsed.wired.length).toBeGreaterThan(0)
  })

  it('the real checker exits 0 on the clean tree', () => {
    const code = (() => {
      try {
        execFileSync('node', [SCRIPT], { cwd: ROOT, stdio: 'pipe' })
        return 0
      } catch (e: unknown) {
        return (e as { status?: number }).status ?? 1
      }
    })()
    expect(code).toBe(0)
  })

  it('an un-wired security script fails the checker (negative control)', () => {
    const orphan = join(fixture, 'scripts/security/orphan-gate.mjs')
    writeFileSync(orphan, 'process.exit(0)\n')
    try {
      let code = 0
      try {
        execFileSync('node', [SCRIPT, '--json', '--root', fixture], { stdio: 'pipe' })
      } catch (e: unknown) {
        code = (e as { status?: number }).status ?? 1
      }
      expect(code).toBe(1)
    } finally {
      rmSync(orphan, { force: true })
    }
  })

  it('classifies wired, helper and orphan scripts correctly', () => {
    // The classifier treats a file imported by a sibling as a helper, not an orphan.
    const out = execFileSync('node', [SCRIPT, '--json', '--root', fixture], { encoding: 'utf8' })
    const parsed = JSON.parse(out)
    expect(parsed.wired).toEqual(expect.arrayContaining(['wired-gate.mjs', 'other-gate.mjs', 'wf-gate.mjs']))
    expect(parsed.helpers).toContain('helper-module.mjs')
    expect(parsed.failing).toEqual([])
  })

  it('the checker is registered in an enforced path', () => {
    // If the wiring checker itself were not wired, it would be the very defect
    // it detects. Guard against that.
    const pkg = JSON.parse(readFileSync(join(ROOT, 'package.json'), 'utf8'))
    const local = readFileSync(join(ROOT, 'scripts/verify-local-ci.sh'), 'utf8')
    const wired = `${pkg.scripts['security:all']} ${local}`
    expect(wired).toContain('check_security_gate_wiring.mjs')
  })
})
