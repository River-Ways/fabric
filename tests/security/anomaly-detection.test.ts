import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'

const source = readFileSync('supabase/functions/security-anomaly-scan/index.ts', 'utf8')

describe('automated anomaly detection', () => {
  it('requires a dedicated cron secret and server-side service credentials', () => {
    expect(source).toContain('SECURITY_ANOMALY_CRON_SECRET')
    expect(source).toContain('x-anomaly-cron-secret')
    expect(source).toContain('SUPABASE_SERVICE_ROLE_KEY')
  })

  it('uses bounded velocity thresholds instead of unbounded scanning', () => {
    expect(source).toContain('WINDOW_MINUTES = 15')
    expect(source).toContain('USER_ACTION_THRESHOLD = 100')
    expect(source).toContain('SENSITIVE_ACTION_THRESHOLD = 20')
    expect(source).toContain('.limit(10000)')
  })

  it('records anomalies through the canonical audit RPC', () => {
    expect(source).toContain('security_anomaly_detected')
    expect(source).toContain('service.rpc("record_audit"')
    expect(source).toContain('automated: true')
  })
})
