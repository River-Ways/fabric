import { describe, expect, it } from 'vitest'
import { summarizeMobSFReport } from '../../scripts/security/mobsf-threshold.mjs'

describe('MobSF severity threshold', () => {
  it('blocks ERROR and CRITICAL findings while retaining warnings and info', () => {
    const summary = summarizeMobSFReport({
      errors: [],
      results: {
        task_hijacking: { metadata: { severity: 'ERROR' }, files: [{ file_path: 'AndroidManifest.xml' }] },
        insecure_storage: { metadata: { severity: 'WARNING' }, files: [{ file_path: 'eventTracker.ts' }] },
        certificate_pinning: { metadata: { severity: 'INFO' } },
      },
    })
    expect(summary.blocking.map((finding) => finding.rule)).toEqual(['task_hijacking'])
    expect(summary.warnings.map((finding) => finding.rule)).toEqual(['insecure_storage'])
    expect(summary.informational.map((finding) => finding.rule)).toEqual(['certificate_pinning'])
  })

  it('does not fail a scan solely because it reports reviewable warnings', () => {
    const summary = summarizeMobSFReport({
      errors: [],
      results: {
        client_side_auth_gate: { metadata: { severity: 'WARNING' } },
        analytics_session_storage: { metadata: { severity: 'WARNING' } },
      },
    })
    expect(summary.blocking).toHaveLength(0)
    expect(summary.warnings).toHaveLength(2)
  })

  it('treats scanner execution errors as blocking', () => {
    const summary = summarizeMobSFReport({ errors: ['scanner failed'], results: {} })
    expect(summary.errors).toEqual(['scanner failed'])
    expect(summary.blocking).toHaveLength(1)
  })
})
