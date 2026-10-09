import { describe, expect, it } from 'vitest'
import { hasValidSecretHeader } from '../../supabase/functions/_shared/request-secret'

describe('internal secret headers', () => {
  it('accepts the configured secret only in the designated header', () => {
    const request = new Request('https://example.test/health', {
      headers: { 'x-cron-secret': 'correct-secret-value' },
    })
    expect(hasValidSecretHeader(request.headers, 'x-cron-secret', 'correct-secret-value')).toBe(true)
  })

  it('rejects a secret supplied only in the URL query string', () => {
    const request = new Request('https://example.test/health?secret=correct-secret-value')
    expect(hasValidSecretHeader(request.headers, 'x-cron-secret', 'correct-secret-value')).toBe(false)
  })

  it('rejects missing or mismatched secrets and fails closed when unconfigured', () => {
    const missing = new Headers()
    expect(hasValidSecretHeader(missing, 'x-cron-secret', 'correct-secret-value')).toBe(false)
    expect(hasValidSecretHeader(new Headers({ 'x-cron-secret': 'wrong' }), 'x-cron-secret', 'correct-secret-value')).toBe(false)
    expect(hasValidSecretHeader(new Headers({ 'x-cron-secret': 'correct-secret-value' }), 'x-cron-secret', null)).toBe(false)
  })
})
