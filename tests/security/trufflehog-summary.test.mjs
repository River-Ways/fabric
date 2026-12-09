import { describe, expect, it } from 'vitest'
import { summarizeTruffleHogJsonl } from '../../scripts/security/trufflehog-summary.mjs'

describe('TruffleHog evidence redaction', () => {
  it('retains detector and git location without copying secret material', () => {
    const raw = JSON.stringify({
      Verified: false,
      DetectorName: 'AWS',
      SourceName: 'Git',
      Raw: 'fixture-secret-do-not-export',
      Redacted: 'fixture-secret-do-not-export',
      SourceMetadata: { Data: { Git: { file: 'scripts/example.py', commit: 'abc123', line: 42 } } },
    })
    const summary = summarizeTruffleHogJsonl(raw)
    expect(summary.findings).toEqual([{
      detector: 'AWS',
      verified: false,
      source: 'Git',
      file: 'scripts/example.py',
      commit: 'abc123',
      line: 42,
    }])
    expect(JSON.stringify(summary)).not.toContain('fixture-secret-do-not-export')
  })

  it('counts verified and unverified results separately', () => {
    const input = [
      JSON.stringify({ Verified: true, DetectorName: 'GitHub', SourceMetadata: { Data: { Git: { file: 'a.txt' } } } }),
      JSON.stringify({ Verified: false, DetectorName: 'AWS', SourceMetadata: { Data: { Git: { file: 'b.txt' } } } }),
    ].join('\n')
    const summary = summarizeTruffleHogJsonl(input)
    expect(summary.verifiedCount).toBe(1)
    expect(summary.unverifiedCount).toBe(1)
  })

  it('handles an empty scan result', () => {
    expect(summarizeTruffleHogJsonl('')).toEqual({
      findings: [],
      verifiedCount: 0,
      unverifiedCount: 0,
    })
  })
})
