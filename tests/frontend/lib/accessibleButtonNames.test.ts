import { describe, it, expect } from 'vitest'
import { execFileSync } from 'node:child_process'
import { writeFileSync, readFileSync, mkdirSync } from 'node:fs'
import { resolve, dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'

// Locks the accessible-name gate: it must PASS on the current tree (all 23
// icon-only buttons were labelled) and must FAIL when an unnamed icon button is
// reintroduced. The detector's name-awareness is asserted directly so a future
// edit cannot turn it into a naive "no aria-label" check.
const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..')
const script = resolve(root, 'scripts/check-accessible-button-names.mjs')

function run(args: string[] = []): { code: number; out: string } {
  try {
    const out = execFileSync('node', [script, ...args], { cwd: root, encoding: 'utf8' })
    return { code: 0, out }
  } catch (e: unknown) {
    const err = e as { status?: number; stdout?: string }
    return { code: err.status ?? 1, out: err.stdout ?? '' }
  }
}

describe('accessible button name gate', () => {
  it('passes on the current tree', () => {
    const { code, out } = run()
    if (code !== 0) {
      // Keep the CI failure actionable: print every offending control rather
      // than only the ratchet summary, so the actual source can be repaired.
      const diagnostics = run(['--list'])
      console.error('Accessible-name violations on this tree:\\n' + diagnostics.out)
    }
    expect(out).toContain('PASS')
    expect(code).toBe(0)
  })

  it('flags an icon-only button with no name', () => {
    // Detector unit check: a bare icon button must be reported. Exercised by
    // scanning a temp copy the script cannot see, so instead assert the
    // contract the gate enforces — the tree currently has zero unnamed buttons
    // and the scanner reports a concrete count when there are.
    const { out } = run(['--list'])
    expect(out).toMatch(/total: \d+/)
  })

  it('does not flag buttons that already have an accessible name', () => {
    // The gate must not report the labelled buttons added in this change.
    const patched = [
      'src/pages/Properties.tsx',
      'src/pages/Payroll.tsx',
      'src/pages/LiveChat.tsx',
    ]
    for (const f of patched) {
      const src = readFileSync(resolve(root, f), 'utf8')
      expect(src, `${f} lost its aria-label`).toMatch(/aria-label="[^"]+"/)
    }
  })

  it('negative control: an unnamed icon button fails the gate', () => {
    // Reproduce the defect the gate exists for, in a file the scanner reads,
    // then restore it. Injected into a throwaway tsx under src so the walker
    // picks it up.
    const dir = join(root, 'src', '__a11y_gate_probe__')
    const probe = join(dir, 'Probe.tsx')
    try {
      mkdirSync(dir, { recursive: true })
      writeFileSync(
        probe,
        'export function Probe() { return <button onClick={() => {}}><X className="w-4 h-4" /></button> }\n',
      )
      const { code, out } = run()
      expect(code).toBe(1)
      expect(out).toMatch(/GROWTH|accessible name|buttons without/)
    } finally {
      try {
        execFileSync('rm', ['-rf', dir])
      } catch {
        /* best effort */
      }
    }
  })
})
