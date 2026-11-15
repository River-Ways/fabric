import { describe, expect, it } from 'vitest'
import { getPaymentDirection, isRecognizedPaymentStatus } from '../../../src/lib/finance/paymentLedger'

describe('payment ledger reporting semantics', () => {
  it.each([
    [{ type: 'income', payment_type: 'receive' }, 'income'],
    [{ type: 'receive', payment_type: 'receive' }, 'income'],
    [{ type: 'expense', payment_type: 'pay' }, 'expense'],
    [{ type: 'pay', payment_type: 'pay' }, 'expense'],
    [{ type: 'internal', payment_type: 'internal' }, 'other'],
  ] as const)('normalizes %j into %s', (payment, expected) => {
    expect(getPaymentDirection(payment)).toBe(expected)
  })

  it.each(['successful', 'completed', 'partially_refunded', null])(
    'includes recognized ledger status %s',
    (status) => expect(isRecognizedPaymentStatus(status)).toBe(true),
  )

  it.each(['pending', 'processing', 'failed', 'cancelled', 'refunded'])(
    'excludes unconfirmed or fully refunded status %s from totals',
    (status) => expect(isRecognizedPaymentStatus(status)).toBe(false),
  )
})
