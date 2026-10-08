import { describe, expect, it } from 'vitest'
import { inferSarahActionIntent } from '../../../src/lib/sarahActionIntent'

/**
 * Consequential actions must never execute silently. These tests lock the
 * confirmation contract: what changes, which record, what risk, and whether an
 * approver is required.
 */
describe('Sarah action intent — confirmation depth', () => {
  it('names the record that will change instead of a bare verb', () => {
    expect(inferSarahActionIntent('Create a task to call the lead', 'create_task').affectedObject).toBe('Tasks')
    expect(inferSarahActionIntent('Send a notification to Ada', 'send_notification').affectedObject).toBe('Notifications')
    expect(inferSarahActionIntent('Move this deal to won', 'update_deal').affectedObject).toBe('Deals')
  })

  it('states concretely what will happen', () => {
    const intent = inferSarahActionIntent('Create a task to call the lead tomorrow', 'create_task')
    expect(intent.consequence).toContain('Tasks')
    expect(intent.consequence).toContain('call the lead tomorrow')
    expect(intent.consequence.toLowerCase()).not.toContain('undefined')
  })

  it('keeps an ordinary reversible task low risk with no approver', () => {
    const intent = inferSarahActionIntent('Create a task to call the lead tomorrow', 'create_task')
    expect(intent.risk).toBe('low')
    expect(intent.requiresApproval).toBe(false)
    expect(intent.affects).toContain('Only this record changes')
  })

  it('always requires approval for deal mutations', () => {
    const intent = inferSarahActionIntent('Move this deal to won', 'update_deal')
    expect(intent.requiresApproval).toBe(true)
    expect(intent.risk).toBe('medium')
  })

  it('escalates money to high risk and demands an approver', () => {
    const intent = inferSarahActionIntent('Send a notification to approve the payment', 'send_notification')
    expect(intent.risk).toBe('high')
    expect(intent.requiresApproval).toBe(true)
    expect(intent.affects).toContain('money')
  })

  it('escalates irreversible actions above money', () => {
    const intent = inferSarahActionIntent('Delete the old tasks', 'create_task')
    expect(intent.risk).toBe('critical')
    expect(intent.requiresApproval).toBe(true)
    expect(intent.affects).toContain('cannot be undone')
  })

  it('treats customer-visible actions as consequential', () => {
    const intent = inferSarahActionIntent('Create a task to email the customer an update', 'create_task')
    expect(intent.requiresApproval).toBe(true)
    expect(intent.affects).toContain('outside the business')
  })

  it('never leaves a consequential request without an approval requirement', () => {
    const consequential = [
      'Delete the invoice',
      'Pay the vendor',
      'Refund the customer',
      'Approve the budget',
      'Change permissions for Ada',
      'Cancel the subscription',
    ]
    for (const request of consequential) {
      const intent = inferSarahActionIntent(request, 'create_task')
      expect(intent.requiresApproval).toBe(true)
      expect(intent.risk).not.toBe('low')
    }
  })

  it('always explains itself in user language', () => {
    for (const request of ['Create a task', 'Delete everything', 'Pay the vendor']) {
      const intent = inferSarahActionIntent(request, 'create_task')
      expect(intent.rationale.length).toBeGreaterThan(10)
      expect(intent.consequence.length).toBeGreaterThan(10)
      expect(intent.affects.length).toBeGreaterThan(10)
      expect(`${intent.rationale} ${intent.consequence} ${intent.affects}`).not.toContain('undefined')
    }
  })

  it('keeps the executable action domain bounded', () => {
    // The server executes only these three action types; the intent must never
    // describe an action the backend cannot perform.
    for (const actionType of ['create_task', 'send_notification', 'update_deal'] as const) {
      expect(inferSarahActionIntent('do something', actionType).actionType).toBe(actionType)
    }
  })
})