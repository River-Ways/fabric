import { describe, expect, it } from 'vitest'
import { hasRunnerLabel } from '../../../scripts/lib/runner-targets.mjs'

describe('Ads Readiness runner target parsing', () => {
  it('recognizes the avenize-free label among additional self-hosted labels', () => {
    expect(hasRunnerLabel('runs-on: [self-hosted, Windows, X64, avenize-free]', 'avenize-free')).toBe(true)
  })

  it('recognizes a hosted scalar runner exactly', () => {
    expect(hasRunnerLabel('runs-on: ubuntu-24.04', 'ubuntu-24.04')).toBe(true)
  })

  it('does not accept a substring or a missing custom label', () => {
    expect(hasRunnerLabel('runs-on: [self-hosted, Windows, X64, avenize-free-extra]', 'avenize-free')).toBe(false)
    expect(hasRunnerLabel('runs-on: [self-hosted, Windows, X64]', 'avenize-free')).toBe(false)
  })

  it('handles quoted labels and case-insensitive GitHub labels', () => {
    expect(hasRunnerLabel("runs-on: ['self-hosted', 'Windows', 'X64', 'Avenize-Free']", 'avenize-free')).toBe(true)
  })

  it('supports YAML block sequences and inline comments', () => {
    expect(hasRunnerLabel('jobs:\\n  certify:\\n    runs-on:\\n      - self-hosted\\n      - Windows\\n      - avenize-free\\n    steps: []', 'avenize-free')).toBe(true)
    expect(hasRunnerLabel('runs-on: ubuntu-24.04 # GitHub-hosted fallback', 'ubuntu-24.04')).toBe(true)
    expect(hasRunnerLabel('runs-on: [self-hosted, avenize-free] # owner runner', 'avenize-free')).toBe(true)
  })

  it('does not split commas inside quoted labels', () => {
    expect(hasRunnerLabel("runs-on: ['self,hosted', 'avenize-free']", 'avenize-free')).toBe(true)
  })

  it('fails closed for absent or malformed workflow input', () => {
    expect(hasRunnerLabel(null, 'avenize-free')).toBe(false)
    expect(hasRunnerLabel('runs-on: [self-hosted, avenize-free', 'avenize-free')).toBe(false)
  })
})
