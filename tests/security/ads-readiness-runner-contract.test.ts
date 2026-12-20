import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'

describe('ads readiness free runner detection', () => {
  it('recognizes the documented Windows runner with additional platform labels', () => {
    const workflow = readFileSync('.github/workflows/free-self-hosted-certification.yml', 'utf8')
    const gate = readFileSync('scripts/ads-readiness-gate.mjs', 'utf8')
    const detectorLine = gate.split('\n').find((line) => line.includes('Full free self-hosted certification workflow targets')) ?? ''
    const detector = /runs-on:\s*\[\s*self-hosted\s*,[^\]]*\bavenize-free\b[^\]]*\]/
    const runnerLabels = workflow.match(/runs-on:\s*\[([^\]]+)\]/)?.[1] ?? ''
    const labels = runnerLabels.split(',').map((label) => label.trim())

    expect(labels).toEqual(expect.arrayContaining(['self-hosted', 'Windows', 'X64', 'avenize-free']))
    expect(detectorLine).toContain('freeSelfHostedCertification ??')
    expect(detectorLine).toContain('avenize-free')
    expect(detector.test(workflow)).toBe(true)
  })
})
