import { describe, expect, it } from 'vitest'
import { validateAdsGateEvidence, workflowHasRunnerLabels } from '../../../scripts/ads-gate-evidence.mjs'

const sha = 'a'.repeat(40)
const now = Date.parse('2026-12-03T12:00:00.000Z')
const entry = (overrides = {}) => ({
  status: 'PASS',
  commit_sha: sha,
  verified_at: '2026-12-03T11:00:00.000Z',
  verifier: 'independent-release-review',
  summary: 'Evidence reviewed against the release candidate',
  url: 'https://github.com/akinsify00511-cpu/fabric/actions/runs/123',
  ...overrides,
})
const manifest = (overrides = {}) => ({
  schema_version: 1,
  commit_sha: sha,
  evidence: Object.fromEntries(['cloudflare_production', 'signup_funnel', 'consent_measurement', 'payment_lifecycle', 'ci_execution', 'security_rls', 'revenue_attribution'].map((key) => [key, entry()])),
  ...overrides,
})

describe('Ads Gate evidence validation', () => {
  it('accepts current evidence tied to the exact checkout SHA', () => {
    const result = validateAdsGateEvidence(manifest(), sha, now)
    expect(result.payment_lifecycle.valid).toBe(true)
    expect(result.ci_execution.valid).toBe(true)
    expect(Object.values(result).every((item) => item.valid)).toBe(true)
  })

  it('blocks evidence from a different commit', () => {
    const result = validateAdsGateEvidence(manifest({ commit_sha: 'b'.repeat(40) }), sha, now)
    expect(result.payment_lifecycle.valid).toBe(false)
    expect(result.payment_lifecycle.reason).toContain('does not match')
  })

  it('blocks stale evidence', () => {
    const result = validateAdsGateEvidence(manifest({ evidence: { ...manifest().evidence, payment_lifecycle: entry({ verified_at: '2026-11-01T00:00:00.000Z' }) } }), sha, now)
    expect(result.payment_lifecycle.reason).toBe('evidence is stale')
  })

  it('blocks evidence without an HTTPS artifact or source URL', () => {
    const result = validateAdsGateEvidence(manifest({ evidence: { ...manifest().evidence, payment_lifecycle: entry({ url: 'http://example.com' }) } }), sha, now)
    expect(result.payment_lifecycle.valid).toBe(false)
  })

  it('blocks missing entries and non-PASS results', () => {
    const result = validateAdsGateEvidence(manifest({ evidence: { ...manifest().evidence, payment_lifecycle: { status: 'BLOCKED' }, ci_execution: null } }), sha, now)
    expect(result.payment_lifecycle.valid).toBe(false)
    expect(result.ci_execution.valid).toBe(false)
  })

  it('blocks future-dated evidence', () => {
    const result = validateAdsGateEvidence(manifest({ evidence: { ...manifest().evidence, payment_lifecycle: entry({ verified_at: '2026-12-04T00:00:00.000Z' }) } }), sha, now)
    expect(result.payment_lifecycle.reason).toBe('evidence timestamp is in the future')
  })
})

describe('Ads Gate runner-label parsing', () => {
  it('accepts required self-hosted labels with additional Windows and X64 labels', () => {
    expect(workflowHasRunnerLabels('runs-on: [self-hosted, Windows, X64, avenize-free]', ['self-hosted', 'avenize-free'])).toBe(true)
  })

  it('matches labels case-insensitively and independent of order', () => {
    expect(workflowHasRunnerLabels("  runs-on: ['AVENIZE-FREE', 'Self-Hosted', 'X64']", ['self-hosted', 'avenize-free'])).toBe(true)
  })

  it('rejects a runner missing a required label', () => {
    expect(workflowHasRunnerLabels('runs-on: [self-hosted, Windows, X64]', ['self-hosted', 'avenize-free'])).toBe(false)
  })
})
