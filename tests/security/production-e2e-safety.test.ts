import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const read = (path: string) => readFileSync(path, 'utf8')

describe('production E2E safety boundary', () => {
  it('requires explicit approval before production write journeys', () => {
    expect(read('scripts/e2e-production.sh')).toContain('ALLOW_MUTATING_PRODUCTION_E2E')
    expect(read('scripts/avenize_control_plane.py')).toContain('ALLOW_MUTATING_PRODUCTION_E2E')
  })

  it('never deletes an existing E2E business during cleanup', () => {
    const script = read('scripts/e2e-production.sh')
    expect(script).toContain('CREATED_BUSINESS_ID')
    expect(script).toContain('businesses?id=eq.${CREATED_BUSINESS_ID}')
    expect(script).not.toContain('businesses?id=eq.${BUSINESS_ID}')
  })

  it('cleans only test records created by the journey', () => {
    const script = read('scripts/e2e-production.sh')
    for (const id of ['CONTACT_ID', 'DEAL_ID', 'TASK_ID', 'EVENT_ID']) {
      expect(script).toContain(id)
    }
  })

  it('does not initiate live Paystack checkout as part of production smoke', () => {
    expect(read('scripts/e2e-production.sh')).not.toContain('createCheckout')
  })

  it('does not provision disposable certification admins without explicit opt-in', () => {
    expect(read('scripts/governance/production_certification.py')).toContain('ALLOW_DISPOSABLE_PRODUCTION_CERTIFICATION')
  })
})
