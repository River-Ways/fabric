import type { BusinessFunction, Seniority } from './functionHome'
import type { ComplexityLevel } from './useExperienceContext'

export interface AdaptiveNavigationItem {
  to: string
  label: string
  toolKey?: string
}

export interface AdaptiveNavigationGroup<TItem extends AdaptiveNavigationItem = AdaptiveNavigationItem> {
  id: string
  label: string
  items: TItem[]
}

export interface AdaptiveNavigationProfile {
  businessFunction: BusinessFunction
  seniority: Seniority
  complexity: ComplexityLevel
  industry?: string | null
  activeTools?: readonly string[]
}

const FUNCTION_GROUP_ORDER: Record<BusinessFunction, string[]> = {
  general: ['home', 'reach', 'money', 'operations', 'people'],
  marketing: ['reach', 'home', 'operations', 'money', 'people'],
  sales: ['reach', 'home', 'money', 'operations', 'people'],
  finance: ['money', 'home', 'operations', 'reach', 'people'],
  hr: ['people', 'home', 'operations', 'reach', 'money'],
  operations: ['operations', 'home', 'money', 'reach', 'people'],
  projects: ['operations', 'home', 'reach', 'money', 'people'],
}

const ROLE_GROUP_ORDER: Record<Seniority, string[]> = {
  executive: ['home', 'money', 'reach', 'operations', 'people'],
  manager: ['home', 'operations', 'reach', 'money', 'people'],
  lead: ['operations', 'home', 'reach', 'people', 'money'],
  individual: ['operations', 'home', 'people', 'reach', 'money'],
}

const FUNCTION_ROUTE_PRIORITY: Record<BusinessFunction, string[]> = {
  general: ['/app', '/app/cockpit', '/app/intelligence', '/app/tasks', '/app/crm', '/app/finance', '/app/projects'],
  marketing: ['/app/campaigns', '/app/social', '/app/leads', '/app/discovery', '/app/crm', '/app'],
  sales: ['/app/crm', '/app/leads', '/app/quotes', '/app/orders', '/app/requests', '/app'],
  finance: ['/app/finance', '/app/invoices', '/app/payments', '/app/cashflow', '/app/expenses', '/app/accounting', '/app'],
  hr: ['/app/hr', '/app/attendance', '/app/leave', '/app/recruitment', '/app/appraisals', '/app'],
  operations: ['/app/tasks', '/app/projects', '/app/inventory', '/app/procurement', '/app/approvals', '/app'],
  projects: ['/app/projects', '/app/tasks', '/app/calendar', '/app/operations', '/app/approvals', '/app'],
}

const ROLE_ROUTE_PRIORITY: Record<Seniority, string[]> = {
  executive: ['/app/cockpit', '/app/intelligence', '/app/finance', '/app/reports', '/app/crm'],
  manager: ['/app/tasks', '/app/approvals', '/app/projects', '/app/calendar'],
  lead: ['/app/tasks', '/app/projects', '/app/calendar', '/app/chat'],
  individual: ['/app/tasks', '/app/calendar', '/app/chat', '/app/time', '/app/knowledge'],
}

function unique(values: string[]): string[] {
  return [...new Set(values)]
}

function industryLabels(industry: string | null | undefined): Record<string, string> {
  const value = (industry ?? '').toLowerCase()
  if (/retail|e.?commerce|wholesale|consumer goods/.test(value)) {
    return { reach: 'Customers', money: 'Sales & Money', operations: 'Stock & Fulfilment' }
  }
  if (/professional services|consulting|agency|accounting|legal services/.test(value)) {
    return { reach: 'Clients', money: 'Finance', operations: 'Client Delivery' }
  }
  if (/construction|real estate|property|engineering/.test(value)) {
    return { reach: 'Clients & Sites', money: 'Finance', operations: 'Projects & Delivery' }
  }
  if (/manufactur|production|factory/.test(value)) {
    return { reach: 'Customers', money: 'Finance', operations: 'Production' }
  }
  return {}
}

function featuredLimit(complexity: ComplexityLevel, seniority: Seniority): number {
  if (seniority === 'individual') return 3
  if (complexity === 'solo') return 3
  if (complexity === 'small') return 4
  if (complexity === 'mid') return 5
  return 6
}

/**
 * Reorganizes only the already-authorized items supplied by the caller.
 * It creates a concise "For You" strip, then keeps every remaining item in
 * its category so personalization never becomes an access-control decision
 * or makes a permitted feature undiscoverable.
 */
export function personalizeNavigation<TItem extends AdaptiveNavigationItem, TGroup extends AdaptiveNavigationGroup<TItem>>(
  groups: TGroup[],
  profile: AdaptiveNavigationProfile,
): { featuredItems: TItem[]; groups: TGroup[] } {
  const functionOrder = FUNCTION_GROUP_ORDER[profile.businessFunction]
  const roleOrder = ROLE_GROUP_ORDER[profile.seniority]
  const groupOrder = profile.seniority === 'executive' || (profile.seniority === 'individual' && profile.businessFunction === 'general')
    ? roleOrder
    : unique([...functionOrder.slice(0, 2), ...roleOrder, ...functionOrder])
  const groupRank = (id: string) => {
    const index = groupOrder.indexOf(id)
    return index < 0 ? groupOrder.length : index
  }
  const labels = industryLabels(profile.industry)
  const orderedGroups = groups
    .map((group) => ({
      ...group,
      label: labels[group.id] ?? group.label,
      items: [...group.items],
    }))
    .sort((a, b) => groupRank(a.id) - groupRank(b.id))

  const roleRoutes = ROLE_ROUTE_PRIORITY[profile.seniority]
  const functionRoutes = FUNCTION_ROUTE_PRIORITY[profile.businessFunction]
  const functionRoutesWithoutHome = functionRoutes.filter((route) => route !== '/app')
  const routes = profile.seniority === 'executive'
    ? unique([...roleRoutes.slice(0, 2), ...functionRoutesWithoutHome, ...roleRoutes, '/app'])
    : profile.seniority === 'individual'
      ? profile.businessFunction === 'general'
        ? unique([...roleRoutes, ...functionRoutesWithoutHome, '/app'])
        : unique([...functionRoutesWithoutHome.slice(0, 2), ...roleRoutes, ...functionRoutesWithoutHome.slice(2), '/app'])
      : unique([...functionRoutesWithoutHome, ...roleRoutes, '/app'])
  const routeRank = (route: string) => {
    const index = routes.indexOf(route)
    return index < 0 ? routes.length : index
  }
  const activeTools = new Set(profile.activeTools ?? [])
  const candidates = orderedGroups.flatMap((group, groupIndex) =>
    group.items.map((item, itemIndex) => ({ item, groupIndex, itemIndex })),
  )
  candidates.sort((a, b) => {
    const routeDifference = routeRank(a.item.to) - routeRank(b.item.to)
    if (routeDifference !== 0) return routeDifference
    const aActive = a.item.toolKey ? activeTools.has(a.item.toolKey) : false
    const bActive = b.item.toolKey ? activeTools.has(b.item.toolKey) : false
    if (aActive !== bActive) return aActive ? -1 : 1
    return a.groupIndex - b.groupIndex || a.itemIndex - b.itemIndex
  })

  const limit = featuredLimit(profile.complexity, profile.seniority)
  const featuredItems = candidates.slice(0, limit).map(({ item }) => item)
  const featuredRoutes = new Set(featuredItems.map((item) => item.to))
  const remainingGroups = orderedGroups
    .map((group) => ({
      ...group,
      items: group.items.filter((item) => !featuredRoutes.has(item.to)),
    }))
    .filter((group) => group.items.length > 0) as TGroup[]

  return { featuredItems, groups: remainingGroups }
}
