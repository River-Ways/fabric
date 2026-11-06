import { describe, expect, it } from 'vitest'
import { classifyPaystackVerification } from '../../../supabase/functions/paystack-webhook/verificationState'

describe('Paystack verification state', () => {
  it('recognizes provider-confirmed success', () => {
    expect(classifyPaystackVerification('success')).toBe('success')
  })

  it.each(['pending', 'processing', 'ongoing', 'queued', '', null, undefined])(
    'keeps an unconfirmed state retryable: %s', (status) => {
      expect(classifyPaystackVerification(status)).toBe('retry')
    },
  )

  it.each(['failed', 'abandoned', 'reversed', 'cancelled'])('classifies terminal non-success: %s', (status) => {
    expect(classifyPaystackVerification(status)).toBe('failed')
  })
})
