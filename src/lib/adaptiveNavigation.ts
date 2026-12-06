import type { BusinessFunction, Seniority } from './functionHome'

export interface AdaptiveNavigationItem {
  to: string
  label: string
  toolKey?: string
}

export interface AdaptiveNavigationGroup<T extends AdaptiveNavigationItem = AdaptiveNavigationItem> {
  id: string
  label: string
  items: T[]
  icon: unknown
  defaultOpen?: boolean
}

interface ProfileGroup {
  id: string
  label: string
  iconFrom: string
  toolKeys: string[]
}

const PROFILES: Partial<Record<BusinessFunction, ProfileGroup[]>> = {
  sales: [
    { id: 'customers', label: 'Customers', iconFrom: 'reach', toolKeys: ['crm', 'social', 'chat', 'meetings', 'tickets'] },
    { id: 'revenue', label: 'Revenue', iconFrom: 'money', toolKeys: ['finance'] },
    { id: 'delivery', label: 'Delivery', iconFrom: 'operations', toolKeys: ['tasks', 'calendar', 'time-tracking', 'projects', 'inventory', 'approvals', 'requisitions'] },
    { id: 'team', label: 'Team', iconFrom: 'people', toolKeys: ['people', 'merit'] },
    { id: 'insights', label: 'Insights & controls', iconFrom: 'home', toolKeys: ['dashboard', 'reports', 'knowledge', 'automations', 'api', 'settings'] },
  ],
  marketing: [
    { id: 'growth', label: 'Growth & audience', iconFrom: 'reach', toolKeys: ['social', 'crm', 'chat', 'meetings', 'tickets'] },
    { id: 'revenue', label: 'Revenue', iconFrom: 'money', toolKeys: ['finance'] },
    { id: 'delivery', label: 'Campaign delivery', iconFrom: 'operations', toolKeys: ['tasks', 'calendar', 'time-tracking', 'projects', 'inventory', 'approvals', 'requisitions'] },
    { id: 'team', label: 'Team', iconFrom: 'people', toolKeys: ['people', 'merit'] },
    { id: 'insights', label: 'Insights & controls', iconFrom: 'home', toolKeys: ['dashboard', 'reports', 'knowledge', 'automations', 'api', 'settings'] },
  ],
  finance: [
    { id: 'money', label: 'Finance & reporting', iconFrom: 'money', toolKeys: ['finance', 'reports'] },
    { id: 'controls', label: 'Governance & controls', iconFrom: 'home', toolKeys: ['dashboard', 'settings', 'api', 'knowledge', 'automations'] },
    { id: 'operations', label: 'Operations', iconFrom: 'operations', toolKeys: ['tasks', 'calendar', 'time-tracking', 'projects', 'inventory', 'approvals', 'requisitions'] },
    { id: 'customers', label: 'Customers', iconFrom: 'reach', toolKeys: ['crm', 'social', 'chat', 'meetings', 'tickets'] },
    { id: 'people', label: 'People', iconFrom: 'people', toolKeys: ['people', 'merit'] },
  ],
  hr: [
    { id: 'people', label: 'People & culture', iconFrom: 'people', toolKeys: ['people', 'merit'] },
    { id: 'team-work', label: 'Team operations', iconFrom: 'operations', toolKeys: ['tasks', 'calendar', 'time-tracking', 'projects', 'chat', 'meetings', 'approvals'] },
    { id: 'business', label: 'Business services', iconFrom: 'reach', toolKeys: ['crm', 'social', 'tickets', 'finance', 'inventory', 'requisitions'] },
    { id: 'insights', label: 'Insights & controls', iconFrom: 'home', toolKeys: ['dashboard', 'reports', 'knowledge', 'automations', 'api', 'settings'] },
  ],
  operations: [
    { id: 'delivery', label: 'Delivery & workflow', iconFrom: 'operations', toolKeys: ['tasks', 'calendar', 'time-tracking', 'projects', 'approvals', 'requisitions'] },
    { id: 'resources', label: 'People & resources', iconFrom: 'people', toolKeys: ['inventory', 'people', 'merit'] },
    { id: 'customers', label: 'Customers', iconFrom: 'reach', toolKeys: ['crm', 'social', 'chat', 'meetings', 'tickets'] },
    { id: 'money', label: 'Finance', iconFrom: 'money', toolKeys: ['finance', 'payroll'] },
    { id: 'insights', label: 'Insights & controls', iconFrom: 'home', toolKeys: ['dashboard', 'reports', 'knowledge', 'automations', 'api', 'settings'] },
  ],
  projects: [
    { id: 'delivery', label: 'Projects & delivery', iconFrom: 'operations', toolKeys: ['projects', 'tasks', 'calendar', 'time-tracking', 'approvals'] },
    { id: 'resources', label: 'People & resources', iconFrom: 'people', toolKeys: ['inventory', 'people', 'merit'] },
    { id: 'customers', label: 'Customers', iconFrom: 'reach', toolKeys: ['crm', 'social', 'chat', 'meetings', 'tickets'] },
    { id: 'money', label: 'Finance', iconFrom: 'money', toolKeys: ['finance', 'payroll'] },
    { id: 'insights', label: 'Insights & controls', iconFrom: 'home', toolKeys: ['dashboard', 'reports', 'knowledge', 'automations', 'api', 'settings'] },
  ],
}

/**
 * Re-compose the navigation catalogue around the user's primary work function.
 * This is presentation-only: callers must still apply tool and module access
 * filters, and routes retain their independent authorization boundaries.
 */
export function adaptNavigationGroups<T extends AdaptiveNavigationItem, G extends AdaptiveNavigationGroup<T>>(
  groups: G[],
  businessFunction: BusinessFunction,
  context: { seniority?: Seniority; industry?: string | null } = {},
): G[] {
  const profile = PROFILES[businessFunction]
  if (!profile && !context.seniority && !context.industry) return groups

  const sourceById = new Map(groups.map((group) => [group.id, group]))
  const allItems = groups.flatMap((group) => group.items)
  const assigned = new Set<string>()
  const composed: G[] = []

  if (profile) {
    let firstVisibleGroup = true
    profile.forEach((definition) => {
      const source = sourceById.get(definition.iconFrom) ?? groups[0]
      if (!source) return
      const items = allItems.filter((item) =>
        !assigned.has(item.to) && Boolean(item.toolKey && definition.toolKeys.includes(item.toolKey)),
      )
      if (items.length === 0) return
      items.forEach((item) => assigned.add(item.to))
      composed.push({
        ...source,
        id: `adaptive-${businessFunction}-${definition.id}`,
        label: definition.label,
        items,
        defaultOpen: firstVisibleGroup,
      })
      firstVisibleGroup = false
    })

    // Keep newly added or unmapped catalogue entries discoverable.
    for (const group of groups) {
      const remaining = group.items.filter((item) => !assigned.has(item.to))
      if (remaining.length) composed.push({ ...group, items: remaining })
    }
  } else {
    // Whole-business users keep the broad groups, but industry and seniority
    // still influence which of those existing groups appears first.
    composed.push(...groups)
  }

  const industry = (context.industry ?? '').toLowerCase()
  const industryKeys =
    /retail|e-commerce|ecommerce|wholesale|distribution/.test(industry)
      ? ['inventory', 'crm', 'finance']
      : /manufactur|construction|logistics|transport|supply chain/.test(industry)
        ? ['inventory', 'projects', 'requisitions', 'tasks']
        : /professional services|consult|agency|software|technology|creative/.test(industry)
          ? ['projects', 'time-tracking', 'crm', 'tasks']
          : /health|medical|clinic|hospital/.test(industry)
            ? ['people', 'calendar', 'tasks', 'inventory']
            : []

  const seniorityKeys =
    context.seniority === 'executive'
      ? ['dashboard', 'reports']
      : context.seniority === 'manager'
        ? ['projects', 'tasks', 'people']
        : context.seniority === 'lead' || context.seniority === 'individual'
          ? ['tasks', 'calendar', 'time-tracking']
          : []

  // Context changes prominence, never availability: access filtering remains in Shell.
  return composed
    .map((group, index) => ({ group, index }))
    .sort((a, b) => {
      const rank = (entry: typeof a) => {
        const keys = entry.group.items.flatMap((item) => item.toolKey ? [item.toolKey] : [])
        const seniorityRank = seniorityKeys.findIndex((key) => keys.includes(key))
        if (seniorityRank >= 0) return seniorityRank
        const industryRank = industryKeys.findIndex((key) => keys.includes(key))
        if (industryRank >= 0) return 10 + industryRank
        return 100 + entry.index
      }
      return rank(a) - rank(b) || a.index - b.index
    })
    .map(({ group }, index) => ({ ...group, defaultOpen: index === 0 }))
}


/** Apply the caller's authorization/entitlement filter, then open the first
 * group that actually contains a visible item. Filtering remains caller-owned. */
export function filterVisibleNavigationGroups<T extends AdaptiveNavigationItem, G extends AdaptiveNavigationGroup<T>>(
  groups: G[],
  isVisible: (item: T) => boolean,
): Array<Omit<G, 'items' | 'defaultOpen'> & { items: T[]; defaultOpen: boolean }> {
  return groups
    .map((group) => ({ ...group, items: group.items.filter(isVisible) }))
    .filter((group) => group.items.length > 0)
    .map((group, index) => ({ ...group, defaultOpen: index === 0 }))
}


/**
 * Apply a user's explicit tool order after role/industry composition. This is
 * presentation-only; callers still filter every item through entitlement,
 * role and module authorization before rendering.
 */
export function prioritizeNavigationGroupsByUserOrder<T extends AdaptiveNavigationItem, G extends AdaptiveNavigationGroup<T>>(
  groups: G[],
  toolOrder: string[],
): G[] {
  if (toolOrder.length === 0) return groups
  const order = new Map(toolOrder.map((key, index) => [key, index]))

  return groups
    .map((group, index) => {
      const items = [...group.items].sort((a, b) => {
        const aRank = a.toolKey ? order.get(a.toolKey) : undefined
        const bRank = b.toolKey ? order.get(b.toolKey) : undefined
        if (aRank === undefined && bRank === undefined) return 0
        if (aRank === undefined) return 1
        if (bRank === undefined) return -1
        return aRank - bRank
      })
      const groupRank = items.reduce((rank, item) => {
        const itemRank = item.toolKey ? order.get(item.toolKey) : undefined
        return itemRank === undefined ? rank : Math.min(rank, itemRank)
      }, Number.POSITIVE_INFINITY)
      return { group: { ...group, items }, index, groupRank }
    })
    .sort((a, b) => a.groupRank - b.groupRank || a.index - b.index)
    .map(({ group }) => group)
}
