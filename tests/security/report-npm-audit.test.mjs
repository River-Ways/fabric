import test from 'node:test'
import assert from 'node:assert/strict'
import { formatAuditReport, hasHighOrCritical, parseAuditReport } from '../../scripts/report-npm-audit.mjs'

test('parses npm audit v2 counts and sorts critical findings before lower severities', () => {
  const report = parseAuditReport(JSON.stringify({
    auditReportVersion: 2,
    metadata: { vulnerabilities: { info: 0, low: 1, moderate: 2, high: 1, critical: 1, total: 5 } },
    vulnerabilities: {
      'pkg-high': { severity: 'high', isDirect: true, range: '<2.0.0', via: [{ title: 'Remote code execution' }], fixAvailable: { name: 'pkg-high', version: '2.0.0' } },
      'pkg-low': { severity: 'low', isDirect: false, range: '<1.1.0', via: ['pkg-parent'], fixAvailable: false },
      'pkg-critical': { severity: 'critical', isDirect: false, range: '<3.0.0', via: [{ title: 'Prototype pollution' }], fixAvailable: true },
    },
  }))

  assert.deepEqual(report.counts, { critical: 1, high: 1, moderate: 2, low: 1, info: 0, total: 5 })
  assert.deepEqual(report.vulnerabilities.map(item => item.name), ['pkg-critical', 'pkg-high', 'pkg-low'])
  assert.equal(report.vulnerabilities[0].fixAvailable, 'yes')
  assert.equal(report.vulnerabilities[1].direct, true)
  assert.equal(hasHighOrCritical(report), true)
  assert.match(formatAuditReport(report), /critical=1 high=1 moderate=2 low=1 info=0/)
  assert.match(formatAuditReport(report), /Remote code execution/)
})

test('does not fail the high-severity policy for low and moderate findings only', () => {
  const report = parseAuditReport(JSON.stringify({
    metadata: { vulnerabilities: { info: 0, low: 1, moderate: 2, high: 0, critical: 0, total: 3 } },
    vulnerabilities: {
      'pkg-low': { severity: 'low', isDirect: false, via: [], fixAvailable: false },
      'pkg-moderate': { severity: 'moderate', isDirect: true, via: [], fixAvailable: { name: 'pkg-moderate', version: '2.0.0' } },
    },
  }))
  assert.equal(hasHighOrCritical(report), false)
})

test('fails closed on malformed, incomplete, or inconsistent audit output', () => {
  assert.throws(() => parseAuditReport('{not-json'), /not valid JSON/)
  assert.throws(() => parseAuditReport(JSON.stringify({ error: { code: 'ENOAUDIT' } })), /missing metadata\.vulnerabilities/)
  assert.throws(() => parseAuditReport(JSON.stringify({
    metadata: { vulnerabilities: { high: -1 } },
    vulnerabilities: {},
  })), /invalid high vulnerability count/)
})

test('rejects malformed vulnerability entries instead of hiding them', () => {
  assert.throws(() => parseAuditReport(JSON.stringify({
    metadata: { vulnerabilities: { total: 1 } },
    vulnerabilities: { broken: null },
  })), /invalid entry for broken/)
})
