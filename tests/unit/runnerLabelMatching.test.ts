import { readFileSync } from 'node:fs'
import path from 'node:path'
import { describe, expect, it } from 'vitest'
import { parseRunsOnLabels, runsOnHosted, runsOnSelfHostedFree } from '../../scripts/lib/runner-labels.mjs'

const repoRoot = path.resolve(import.meta.dirname, '../..')
const read = (relative) => readFileSync(path.join(repoRoot, relative), 'utf8')

describe('runs-on label parsing', () => {
  it('parses a bracketed label set', () => {
    expect(parseRunsOnLabels('    runs-on: [self-hosted, Windows, X64, avenize-free]')).toEqual([
      ['self-hosted', 'Windows', 'X64', 'avenize-free'],
    ])
  })

  it('parses a scalar label', () => {
    expect(parseRunsOnLabels('    runs-on: ubuntu-24.04')).toEqual([['ubuntu-24.04']])
  })

  it('parses multiple declarations in one file', () => {
    const workflow = ['jobs:', '  a:', '    runs-on: ubuntu-latest', '  b:', '    runs-on: [self-hosted, avenize-free]'].join('\n')
    expect(parseRunsOnLabels(workflow)).toHaveLength(2)
  })

  it('returns no declarations for non-string input', () => {
    expect(parseRunsOnLabels(undefined)).toEqual([])
  })

  it('does not match an unrelated key containing runs-on', () => {
    expect(parseRunsOnLabels('    not-runs-on: ubuntu-latest')).toEqual([])
  })
})

describe('self-hosted avenize-free detection', () => {
  it('accepts the documented four-label declaration', () => {
    expect(runsOnSelfHostedFree('    runs-on: [self-hosted, Windows, X64, avenize-free]')).toBe(true)
  })

  it('accepts the minimal two-label declaration', () => {
    expect(runsOnSelfHostedFree('    runs-on: [self-hosted, avenize-free]')).toBe(true)
  })

  it('tolerates reordered labels', () => {
    expect(runsOnSelfHostedFree('    runs-on: [avenize-free, self-hosted, Linux]')).toBe(true)
  })

  it('tolerates quoted labels', () => {
    expect(runsOnSelfHostedFree("    runs-on: ['self-hosted', 'avenize-free']")).toBe(true)
  })

  it('rejects a hosted runner', () => {
    expect(runsOnSelfHostedFree('    runs-on: ubuntu-24.04')).toBe(false)
  })

  it('rejects a self-hosted runner without the avenize-free label', () => {
    expect(runsOnSelfHostedFree('    runs-on: [self-hosted, Linux, X64]')).toBe(false)
  })

  it('rejects undefined workflow content', () => {
    expect(runsOnSelfHostedFree(undefined)).toBe(false)
  })
})

describe('hosted runner detection', () => {
  it('detects ubuntu, windows and macos hosted labels', () => {
    expect(runsOnHosted('    runs-on: ubuntu-24.04')).toBe(true)
    expect(runsOnHosted('    runs-on: windows-latest')).toBe(true)
    expect(runsOnHosted('    runs-on: macos-14')).toBe(true)
  })

  it('does not treat a self-hosted lane as hosted', () => {
    expect(runsOnHosted('    runs-on: [self-hosted, Windows, X64, avenize-free]')).toBe(false)
  })
})

describe('repository runner wiring', () => {
  // Regression guard: the certification workflow deliberately declares all four
  // labels (see docs/operations/GITHUB_ACTIONS_ZERO_COST_RECOVERY.md). The gate
  // previously required the literal `[self-hosted, avenize-free]` and reported a
  // false FAIL against a more precise, correct declaration.
  it('free-self-hosted-certification targets the avenize-free lane', () => {
    expect(runsOnSelfHostedFree(read('.github/workflows/free-self-hosted-certification.yml'))).toBe(true)
  })

  it('the certification workflow expects the documented Windows runner', () => {
    const workflow = read('.github/workflows/free-self-hosted-certification.yml')
    expect(workflow).toContain('avenize-free')
    expect(workflow).toContain('$env:RUNNER_OS -ne "Windows"')
  })

  it('free-ci-proof keeps a hosted fallback path', () => {
    expect(runsOnHosted(read('.github/workflows/free-ci-proof.yml'))).toBe(true)
  })
})
