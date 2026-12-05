import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'

describe('ads readiness free runner detection', () => {
  it('recognizes the documented Windows runner with additional platform labels', () => {
    const workflow = readFileSync('.github/workflows/free-self-hosted-certification.yml', 'utf8')
    const gate = readFileSync('scripts/ads-readiness-gate.mjs', 'utf8')
    const runnerLabels = workflow.match(/runs-on:\s*\[([^\]]+)\]/)?.[1] ?? ''
    const labels = runnerLabels.split(',').map((label) => label.trim())

    expect(labels).toContain('self-hosted')
    expect(labels).toContain('Windows')
    expect(labels).toContain('X64')
    expect(labels).toContain('avenize-free')
    expect(gate).toMatch(/runs-on:\\s\*\\s\*\\\[|runs-on:\\s\*\\s\*\\\[/)
    expect(/runs-on:\s*\[\s*self-hosted\s*,[^\]]*\bavenize-free\b[^\]]*\]/.test(workflow)).toBe(true)
  })
})
