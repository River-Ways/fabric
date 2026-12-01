import { test, expect } from '@playwright/test'

// Authentication boundary smoke tests for every canonical module route.
// These do not certify module entitlements or authenticated data workflows.
const moduleRoutes = [
  ['finance', 'finance'],
  ['chat', 'chat'],
  ['crm', 'crm'],
  ['tasks', 'tasks'],
  ['reports', 'reports'],
  ['hr', 'hr'],
  ['projects', 'projects'],
  ['inventory', 'inventory'],
  ['knowledge', 'knowledge'],
  ['approvals', 'approvals'],
  ['calendar', 'calendar'],
  ['legal', 'legal'],
  ['procurement', 'procurement'],
  ['intelligence', 'intelligence'],
  ['market', 'market'],
  ['memory', 'memory'],
  ['reality_gap', 'reality-gap'],
  ['self_audit', 'self-audit'],
  ['cockpit', 'cockpit'],
  ['wall', 'wall'],
  ['automations', 'automations'],
  ['sso', 'sso'],
  ['api', 'api'],
  ['multi_company', 'organization'],
  ['security', 'security'],
  ['discovery', 'discovery'],
] as const

for (const [module, route] of moduleRoutes) {
  test('unauthenticated user cannot open ' + module + ' module route', async ({ page }) => {
    await page.goto('/app/' + route)
    await expect(page).toHaveURL(/\/login(?:\?|$)/)
  })
}
