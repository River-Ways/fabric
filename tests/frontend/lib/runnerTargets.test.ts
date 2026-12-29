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

  it('fails closed for absent or malformed workflow input', () => {
    expect(hasRunnerLabel(null, 'avenize-free')).toBe(false)
    expect(hasRunnerLabel('runs-on: [self-hosted, avenize-free', 'avenize-free')).toBe(false)
  })
})
