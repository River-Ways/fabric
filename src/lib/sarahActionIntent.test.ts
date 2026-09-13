import { describe, expect, it } from 'vitest'
import { inferSarahActionIntent } from './sarahActionIntent'

describe('Sarah action intent', () => {
  it('keeps ordinary task creation low risk', () => {
    const intent = inferSarahActionIntent('Create a task to call the lead tomorrow', 'create_task')
    expect(intent.risk).toBe('low')
    expect(intent.requiresApproval).toBe(false)
  })

  it('requires approval for deal mutations', () => {
    const intent = inferSarahActionIntent('Move this deal to won', 'update_deal')
    expect(intent.risk).toBe('medium')
    expect(intent.requiresApproval).toBe(true)
  })

  it('detects consequential verbs in otherwise simple actions', () => {
    const intent = inferSarahActionIntent('Send a notification to approve the payment', 'send_notification')
    expect(intent.requiresApproval).toBe(true)
  })
})
