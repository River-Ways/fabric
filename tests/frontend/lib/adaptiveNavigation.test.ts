import { describe, expect, it } from 'vitest'
import { personalizeNavigation, type AdaptiveNavigationGroup } from '../../../src/lib/adaptiveNavigation'

type Item = { to: string; label: string; toolKey?: string }
const groups: AdaptiveNavigationGroup<Item>[] = [
  { id: 'home', label: 'Home', items: [
    { to: '/app', label: 'Dashboard', toolKey: 'dashboard' },
    { to: '/app/cockpit', label: 'Executive Cockpit', toolKey: 'dashboard' },
    { to: '/app/intelligence', label: 'Insights', toolKey: 'dashboard' },
  ] },
  { id: 'reach', label: 'Reach', items: [
    { to: '/app/crm', label: 'CRM', toolKey: 'crm' },
    { to: '/app/leads', label: 'Leads', toolKey: 'crm' },
    { to: '/app/campaigns', label: 'Campaigns', toolKey: 'campaigns' },
  ] },
  { id: 'money', label: 'Money', items: [
    { to: '/app/finance', label: 'Finance', toolKey: 'finance' },
    { to: '/app/invoices', label: 'Invoices', toolKey: 'payments' },
  ] },
  { id: 'operations', label: 'Operations', items: [
    { to: '/app/tasks', label: 'Tasks', toolKey: 'tasks' },
    { to: '/app/projects', label: 'Projects', toolKey: 'projects' },
    { to: '/app/calendar', label: 'Calendar', toolKey: 'calendar' },
  ] },
  { id: 'people', label: 'People', items: [
    { to: '/app/hr', label: 'Team', toolKey: 'people' },
  ] },
]

describe('needs-based navigation', () => {
  it('prioritizes finance workflows for finance users and labels their industry context', () => {
    const result = personalizeNavigation(groups, {
      businessFunction: 'finance',
      seniority: 'manager',
      complexity: 'small',
      industry: 'professional services',
      activeTools: ['finance', 'payments'],
    })
    expect(result.featuredItems.map((item) => item.to)).toEqual([
      '/app/finance', '/app/invoices', '/app/tasks', '/app/projects',
    ])
    expect(result.groups.find((group) => group.id === 'reach')?.label).toBe('Clients')
    expect(result.groups.some((group) => group.items.some((item) => item.to === '/app/finance'))).toBe(false)
  })

  it('prioritizes sales tools for sales users without removing other discoverable tools', () => {
    const result = personalizeNavigation(groups, {
      businessFunction: 'sales',
      seniority: 'manager',
      complexity: 'mid',
      activeTools: ['crm'],
    })
    expect(result.featuredItems.map((item) => item.to).slice(0, 2)).toEqual(['/app/crm', '/app/leads'])
    expect(result.groups.some((group) => group.items.some((item) => item.to === '/app/campaigns'))).toBe(true)
  })

  it('keeps the featured set compact for individual users and solo businesses', () => {
    const result = personalizeNavigation(groups, {
      businessFunction: 'general',
      seniority: 'individual',
      complexity: 'solo',
    })
    expect(result.featuredItems).toHaveLength(3)
    expect(result.groups.flatMap((group) => group.items).length + result.featuredItems.length)
      .toBe(groups.flatMap((group) => group.items).length)
  })

  it('does not invent access: it only reorganizes the items supplied to it', () => {
    const authorizedOnly: AdaptiveNavigationGroup<Item>[] = [
      { id: 'money', label: 'Money', items: [{ to: '/app/finance', label: 'Finance', toolKey: 'finance' }] },
    ]
    const result = personalizeNavigation(authorizedOnly, {
      businessFunction: 'marketing',
      seniority: 'individual',
      complexity: 'small',
    })
    expect(result.featuredItems.map((item) => item.to)).toEqual(['/app/finance'])
    expect(result.groups).toEqual([])
  })
})
