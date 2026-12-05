import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'

describe('ads readiness free runner detection', () => {
  it('recognizes the documented Windows runner with additional platform labels', () => {
    const workflow = readFileSync('.github/workflows/free-self-hosted-certification.yml', 'utf8')
    const gate = readFileSync('scripts/ads-readiness-gate.mjs', 'utf8')
    const detector = gate.match(/if \\((\\/runs-on:[\\s\\S]*?\\/)\\.test\\(freeSelfHostedCertification \\?\\? ''\\)\\)/)?.[1]

    expect(detector).toBeTruthy()
    const runnerLabels = workflow.match(/runs-on:\\s*\\[([^\\]]+)\\]/)?.[1] ?? ''
    const labels = runnerLabels.split(',').map((label) => label.trim())

    expect(labels).toEqual(expect.arrayContaining(['self-hosted', 'Windows', 'X64', 'avenize-free']))
    expect(new RegExp(detector!.slice(1, -1)).test(workflow)).toBe(true)
  })
})
