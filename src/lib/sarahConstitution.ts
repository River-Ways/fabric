/**
 * Sarah operating contract — client-side guardrails.
 *
 * This module deliberately contains only deterministic policy. Business facts,
 * permissions and actions remain server-side concerns. The UI must never claim
 * that an action happened unless the backend confirms it.
 */

export type SarahSurface =
  | 'avenize'
  | 'dashboard'
  | 'crm'
  | 'meetings'
  | 'quotes'
  | 'tasks'
  | 'finance'
  | 'calendar'
  | 'chat'
  | 'settings'
  | 'customer_service'
  | 'unknown'

export type SarahKnowledgeState = 'known' | 'inferred' | 'recommended' | 'unknown'

export type SarahAuthority = 'read' | 'recommend' | 'draft' | 'execute' | 'approve' | 'escalate'

export type SarahContext = {
  surface: SarahSurface
  route: string
  entityId?: string
  entityType?: string
}

const SURFACE_ROUTES: Array<[SarahSurface, RegExp]> = [
  ['dashboard', /^\/app\/?$/],
  ['crm', /^\/app\/crm(?:\/|$)/],
  ['meetings', /^\/app\/meetings(?:\/|$)/],
  ['quotes', /^\/app\/(?:quotes|quote)(?:\/|$)/],
  ['tasks', /^\/app\/tasks(?:\/|$)/],
  ['finance', /^\/app\/finance(?:\/|$)/],
  ['calendar', /^\/app\/calendar(?:\/|$)/],
  ['chat', /^\/app\/chat(?:\/|$)/],
  ['settings', /^\/app\/settings(?:\/|$)/],
]

export function surfaceForRoute(route: string): SarahSurface {
  for (const [surface, pattern] of SURFACE_ROUTES) {
    if (pattern.test(route)) return surface
  }
  return route.startsWith('/app') ? 'avenize' : 'unknown'
}

export function createSarahContext(route: string, entityId?: string, entityType?: string): SarahContext {
  return { surface: surfaceForRoute(route), route, ...(entityId ? { entityId } : {}), ...(entityType ? { entityType } : {}) }
}

/**
 * The UI may present an action as available only when the authority is explicit.
 * Read/recommend/draft are safe defaults; execute/approve must be granted by
 * the server and should never be inferred from a chat response.
 */
export function canSarahPerform(authority: SarahAuthority, granted: readonly SarahAuthority[]): boolean {
  return granted.includes(authority)
}

/** Prevent UI copy from turning a recommendation into a false claim of execution. */
export function actionStatusLabel(status: 'recommended' | 'confirmed' | 'failed'): string {
  if (status === 'confirmed') return 'Completed and verified'
  if (status === 'failed') return 'Not completed'
  return 'Recommended — not executed'
}

export function knowledgeLabel(state: SarahKnowledgeState): string {
  switch (state) {
    case 'known': return 'Known'
    case 'inferred': return 'Inferred'
    case 'recommended': return 'Recommendation'
    case 'unknown': return 'Not known'
  }
}
