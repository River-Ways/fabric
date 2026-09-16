import { describe, expect, it } from 'vitest'
import { AVENIZE_BUSINESS_LIFECYCLES, canTransition, transition } from '../../src/lib/platform/stateMachine'
import { assertContract, requireNonNegativeNumber, requireOneOf, validateObject } from '../../src/lib/platform/contracts'
import { createIdempotencyKey } from '../../src/lib/platform/idempotency'


describe('Avenize capability foundation', () => {
  it('enforces the lead-to-revenue lifecycle', () => {
    const definition = AVENIZE_BUSINESS_LIFECYCLES.demand
    expect(canTransition(definition, 'lead', 'request_created')).toBe(true)
    expect(canTransition(definition, 'lead', 'payment_completed')).toBe(false)
    expect(transition(definition, 'quote', 'quote_accepted').to).toBe('accepted')
    expect(() => transition(definition, 'revenue', 'quote_created')).toThrow()
  })

  it('enforces the workday open/close protocol', () => {
    const definition = AVENIZE_BUSINESS_LIFECYCLES.workday
    expect(canTransition(definition, 'not_started', 'check_out')).toBe(false)
    expect(transition(definition, 'working', 'break_start').to).toBe('on_break')
    expect(transition(definition, 'on_break', 'break_end').to).toBe('working')
    expect(transition(definition, 'working', 'check_out').to).toBe('checked_out')
  })

  it('validates business payloads at runtime', () => {
    type Input = { amount: number; status: string }
    const result = validateObject<Input>({ amount: -1, status: 'unknown' }, {
      amount: { required: true, validate: requireNonNegativeNumber },
      status: { required: true, validate: requireOneOf(['draft', 'accepted'] as const) },
    })
    expect(result.ok).toBe(false)
    expect(() => assertContract(result)).toThrow()
  })

  it('generates operation-scoped idempotency keys', () => {
    const key = createIdempotencyKey('payment.verify', 'fixed-seed')
    expect(key).toBe('payment.verify:fixed-seed')
  })
})
