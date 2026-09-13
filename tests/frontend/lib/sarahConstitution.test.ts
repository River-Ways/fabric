import { describe, expect, it } from 'vitest'
import {
  actionStatusLabel,
  canSarahPerform,
  createSarahContext,
  knowledgeLabel,
  surfaceForRoute,
} from '../../../src/lib/sarahConstitution'

describe('Sarah operating contract', () => {
  it('maps app routes to the correct contextual surface', () => {
    expect(surfaceForRoute('/app')).toBe('dashboard')
    expect(surfaceForRoute('/app/crm/customers')).toBe('crm')
    expect(surfaceForRoute('/app/finance/invoices')).toBe('finance')
    expect(surfaceForRoute('/app/meetings/123')).toBe('meetings')
    expect(surfaceForRoute('/outside')).toBe('unknown')
  })

  it('builds explicit context without inventing entities', () => {
    expect(createSarahContext('/app/crm')).toEqual({ surface: 'crm', route: '/app/crm' })
    expect(createSarahContext('/app/crm/123', '123', 'customer')).toEqual({
      surface: 'crm', route: '/app/crm/123', entityId: '123', entityType: 'customer',
    })
  })

  it('never grants execution authority implicitly', () => {
    expect(canSarahPerform('read', ['read', 'recommend'])).toBe(true)
    expect(canSarahPerform('recommend', ['read', 'recommend'])).toBe(true)
    expect(canSarahPerform('execute', ['read', 'recommend'])).toBe(false)
    expect(canSarahPerform('approve', ['read', 'recommend', 'execute'])).toBe(false)
  })

  it('keeps recommendation and execution language distinct', () => {
    expect(actionStatusLabel('recommended')).toMatch(/not executed/i)
    expect(actionStatusLabel('confirmed')).toMatch(/verified/i)
    expect(actionStatusLabel('failed')).toMatch(/not completed/i)
  })

  it('labels knowledge states honestly', () => {
    expect(knowledgeLabel('known')).toBe('Known')
    expect(knowledgeLabel('inferred')).toBe('Inferred')
    expect(knowledgeLabel('recommended')).toBe('Recommendation')
    expect(knowledgeLabel('unknown')).toBe('Not known')
  })
})
