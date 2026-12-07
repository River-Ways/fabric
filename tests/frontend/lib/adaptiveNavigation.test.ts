import { describe, expect, it } from 'vitest'
import { adaptNavigationGroups, filterVisibleNavigationGroups, prioritizeNavigationGroupsByUserOrder } from '../../../src/lib/adaptiveNavigation'

const groups = [
  { id: 'home', label: 'Home', icon: 'home', items: [
    { to: '/app', label: 'Dashboard', toolKey: 'dashboard' },
    { to: '/app/reports', label: 'Reports', toolKey: 'reports' },
  ] },
  { id: 'reach', label: 'Reach', icon: 'users', items: [
    { to: '/app/crm', label: 'CRM', toolKey: 'crm' },
    { to: '/app/chat', label: 'Chat', toolKey: 'chat' },
  ] },
  { id: 'money', label: 'Money', icon: 'wallet', items: [
    { to: '/app/finance', label: 'Finance', toolKey: 'finance' },
  ] },
  { id: 'operations', label: 'Operations', icon: 'work', items: [
    { to: '/app/tasks', label: 'Tasks', toolKey: 'tasks' },
    { to: '/app/inventory', label: 'Inventory', toolKey: 'inventory' },
    { to: '/app/future', label: 'Future tool', toolKey: 'future-tool' },
  ] },
  { id: 'people', label: 'People', icon: 'people', items: [
    { to: '/app/hr', label: 'People', toolKey: 'people' },
  ] },
]

describe('adaptNavigationGroups', () => {
  it('re-groups and prioritizes links around the sales function', () => {
    const result = adaptNavigationGroups(groups, 'sales')
    expect(result[0].label).toBe('Customers')
    expect(result[0].items.map((item) => item.to)).toEqual(['/app/crm', '/app/chat'])
    expect(result.some((group) => group.label === 'Revenue' && group.items.some((item) => item.to === '/app/finance'))).toBe(true)
  })

  it('keeps unmapped future tools discoverable', () => {
    const result = adaptNavigationGroups(groups, 'sales')
    expect(result.flatMap((group) => group.items).map((item) => item.to)).toContain('/app/future')
  })

  it('does not duplicate or lose catalogue entries', () => {
    const result = adaptNavigationGroups(groups, 'finance')
    const routes = result.flatMap((group) => group.items.map((item) => item.to))
    expect(routes).toHaveLength(groups.flatMap((group) => group.items).length)
    expect(new Set(routes).size).toBe(routes.length)
  })

  it('builds distinct work-first groupings for every supported specialist function', () => {
    expect(adaptNavigationGroups(groups, 'marketing')[0].label).toBe('Growth & audience')
    expect(adaptNavigationGroups(groups, 'finance')[0].label).toBe('Finance & reporting')
    expect(adaptNavigationGroups(groups, 'hr')[0].label).toBe('People & culture')
    expect(adaptNavigationGroups(groups, 'operations')[0].label).toBe('Delivery & workflow')
    expect(adaptNavigationGroups(groups, 'projects')[0].label).toBe('Projects & delivery')
  })


  it('prioritizes executive overview before function execution', () => {
    const result = adaptNavigationGroups(groups, 'sales', { seniority: 'executive' })
    expect(result[0].label).toBe('Insights & controls')
    expect(result[0].defaultOpen).toBe(true)
  })

  it('prioritizes day-to-day execution for individual contributors', () => {
    const result = adaptNavigationGroups(groups, 'sales', { seniority: 'individual' })
    expect(result[0].label).toBe('Delivery')
  })

  it('uses industry context to surface relevant resources without dropping other tools', () => {
    const result = adaptNavigationGroups(groups, 'sales', { industry: 'Retail' })
    expect(result[0].label).toBe('Delivery')
    const routes = result.flatMap((group) => group.items.map((item) => item.to))
    expect(routes).toContain('/app/crm')
    expect(routes).toContain('/app/inventory')
  })


  it("orders groups and their items by the user's explicit tool stack", () => {
    const result = prioritizeNavigationGroupsByUserOrder(groups, ['finance', 'chat', 'crm', 'dashboard'])
    expect(result[0].id).toBe('money')
    expect(result[1].id).toBe('reach')
    expect(result[1].items.map((item) => item.toolKey)).toEqual(['chat', 'crm'])
  })

  it('preserves role and industry order when no personal order is configured', () => {
    expect(prioritizeNavigationGroupsByUserOrder(groups, [])).toEqual(groups)
  })

  it('opens the first group that remains after access filtering', () => {
    const groupsWithContext = adaptNavigationGroups(groups, 'sales', { seniority: 'executive' })
    const visible = filterVisibleNavigationGroups(groupsWithContext, (item) => item.toolKey !== 'dashboard' && item.toolKey !== 'reports')
    expect(visible[0].label).toBe('Customers')
    expect(visible[0].defaultOpen).toBe(true)
    expect(visible.every((group) => group.items.length > 0)).toBe(true)
  })

  it('does not let navigation composition grant a hidden item', () => {
    const visible = filterVisibleNavigationGroups(groups, (item) => item.toolKey !== 'finance')
    expect(visible.flatMap((group) => group.items).some((item) => item.toolKey === 'finance')).toBe(false)
  })


  it('uses seniority and industry priorities for whole-business users too', () => {
    expect(adaptNavigationGroups(groups, 'general', { seniority: 'executive' })[0].label).toBe('Home')
    expect(adaptNavigationGroups(groups, 'general', { industry: 'Retail' })[0].label).toBe('Operations')
  })

  it('preserves the default grouping when the function is general', () => {
    expect(adaptNavigationGroups(groups, 'general')).toEqual(groups)
  })
})
