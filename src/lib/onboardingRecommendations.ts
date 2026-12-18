export type OnboardingFirstWin = 'visibility' | 'sales' | 'operations' | 'finance' | 'people'

export const FIRST_WIN_TOOL_KEYS: Record<OnboardingFirstWin, string[]> = {
  visibility: ['reports', 'finance', 'crm', 'projects'],
  sales: ['crm', 'campaigns', 'chat', 'tickets'],
  operations: ['projects', 'tasks', 'calendar', 'inventory', 'time-tracking'],
  finance: ['finance', 'reports', 'approvals'],
  people: ['people', 'tasks', 'calendar', 'chat'],
}

export function getRecommendedToolKeys(
  industry: string,
  firstWin: string | null,
  industryDefaults: Record<string, string[]>,
  selectedToolKeys: string[] = [],
): Set<string> {
  const industryKeys = industryDefaults[industry] ?? industryDefaults.other ?? []
  const firstWinKeys = firstWin && firstWin in FIRST_WIN_TOOL_KEYS
    ? FIRST_WIN_TOOL_KEYS[firstWin as OnboardingFirstWin]
    : []
  return new Set([...industryKeys, ...firstWinKeys, ...selectedToolKeys])
}

export function getVisibleOnboardingTools<T extends { key: string }>(
  allTools: T[],
  recommendedKeys: Set<string>,
  showAll: boolean,
): T[] {
  return showAll ? allTools : allTools.filter((tool) => recommendedKeys.has(tool.key))
}
