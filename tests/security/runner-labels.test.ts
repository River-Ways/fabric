import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { hasRequiredRunnerLabels, parseRunnerLabels } from '../../scripts/lib/runner-labels.mjs'

const required = ['self-hosted', 'Windows', 'X64', 'avenize-free']
const workflow = readFileSync(
  resolve(process.cwd(), '.github/workflows/free-self-hosted-certification.yml'),
  'utf8',
)

describe('free self-hosted runner labels', () => {
  it('recognizes the owner-controlled Windows x64 runner with all required labels', () => {
    expect(parseRunnerLabels(workflow)).toEqual(['self-hosted', 'Windows', 'X64', 'avenize-free'])
    expect(hasRequiredRunnerLabels(workflow, required)).toBe(true)
  })

  it('does not accept a runner that omits the owner-specific label', () => {
    const yaml = 'jobs:\n  certify:\n    runs-on: [self-hosted, Windows, X64]\n'
    expect(hasRequiredRunnerLabels(yaml, required)).toBe(false)
  })

  it('does not accept a hosted runner for the free self-hosted certification job', () => {
    expect(hasRequiredRunnerLabels('jobs:\n  certify:\n    runs-on: ubuntu-24.04\n', required)).toBe(false)
  })

  it('accepts the required labels in a different order', () => {
    const yaml = 'jobs:\n  certify:\n    runs-on: [avenize-free, X64, self-hosted, Windows]\n'
    expect(hasRequiredRunnerLabels(yaml, required)).toBe(true)
  })
})
