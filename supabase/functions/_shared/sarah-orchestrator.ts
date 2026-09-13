import { createSarahDelegationPacket, routeSarahSpecialist, type SarahSpecialist } from './sarah-specialists.ts'

export type SarahRunMode = 'answer' | 'investigate' | 'execute' | 'support'
export type SarahRisk = 'low' | 'medium' | 'high' | 'critical'
export type SarahNodeStatus = 'pending' | 'running' | 'verified' | 'partially_verified' | 'blocked' | 'failed' | 'not_executed'

export type SarahContext = {
  businessId: string
  userId: string
  question: string
  permissions?: string[]
  hasLiveData: boolean
  dataSignals?: string[]
}

export type SarahPlanNode = {
  id: string
  objective: string
  inputs: string[]
  output: string
  risk: SarahRisk
  requiresApproval: boolean
  dependsOn: string[]
  verification: string
  specialist?: SarahSpecialist
}

export type SarahPlan = {
  runId: string
  mode: SarahRunMode
  objective: string
  specialist: SarahSpecialist
  delegation: ReturnType<typeof createSarahDelegationPacket>
  nodes: SarahPlanNode[]
  approvalRequired: boolean
  policy: string
}

const id = () => `sarah_${crypto.randomUUID()}`
const hasAny = (value: string, terms: string[]) => terms.some(term => value.includes(term))

/**
 * Fable-inspired bounded planning. Specialists are routing contracts, not
 * autonomous agents: they receive a minimal packet and cannot execute state
 * changes. Sarah remains the adjudicator and system-of-record boundary.
 */
export function createSarahPlan(ctx: SarahContext): SarahPlan {
  const q = ctx.question.toLowerCase()
  const specialist = routeSarahSpecialist(ctx.question)
  const delegation = createSarahDelegationPacket(specialist, ctx.question)
  const isSupport = specialist === 'customer-service' || hasAny(q, ['customer', 'support', 'ticket'])
  const isInvestigation = hasAny(q, ['why', 'risk', 'problem', 'fall', 'dropped', 'declined', 'investigate', 'what is happening'])
  const isAction = hasAny(q, ['create', 'send', 'update', 'assign', 'approve', 'close', 'refund', 'schedule', 'change', 'fix'])
  const mode: SarahRunMode = isAction ? 'execute' : isSupport ? 'support' : isInvestigation ? 'investigate' : 'answer'
  const risk = (hasAny(q, ['refund', 'payment', 'approve', 'delete', 'permission', 'close']) ? 'high' : isAction ? 'medium' : 'low') as SarahRisk

  const nodes: SarahPlanNode[] = [
    { id: 'understand', objective: 'Classify the request and identify the business decision or outcome.', inputs: ['user request', 'user permissions'], output: 'intent and success criteria', risk: 'low', requiresApproval: false, dependsOn: [], verification: 'intent is explicit and actionable' },
    { id: 'check-data', objective: 'Retrieve only the live Avenize data required for the objective.', inputs: ['intent', 'business context'], output: 'facts and source references', risk: 'low', requiresApproval: false, dependsOn: ['understand'], verification: 'facts come from an accessible Avenize system of record' },
    { id: 'delegate', objective: `Delegate the bounded analysis to the ${specialist} specialist.`, inputs: ['verified intent', 'minimum relevant live data', 'business context'], output: delegation.expectedOutput, risk: 'low', requiresApproval: false, dependsOn: ['check-data'], verification: 'specialist returns evidence for every material claim', specialist },
  ]

  if (mode === 'investigate') nodes.push({ id: 'investigate', objective: 'Test the strongest plausible explanations against live business signals.', inputs: ['specialist findings', 'facts', 'metrics', 'relevant records'], output: 'ranked findings and evidence', risk: 'low', requiresApproval: false, dependsOn: ['delegate'], verification: 'each material finding has supporting evidence', specialist })

  if (mode === 'execute' || mode === 'support') {
    nodes.push({ id: 'act', objective: mode === 'support' ? 'Resolve the support objective using permitted Avenize actions.' : 'Execute the smallest permitted action that achieves the requested outcome.', inputs: ['verified specialist findings', 'user permissions', 'business policy'], output: 'operation result', risk, requiresApproval: risk === 'high' || risk === 'critical', dependsOn: ['delegate'], verification: 'system confirms the requested state change', specialist })
    nodes.push({ id: 'verify', objective: 'Verify the real system state after execution.', inputs: ['operation result', 'system of record'], output: 'verification evidence', risk: 'low', requiresApproval: false, dependsOn: ['act'], verification: 'post-action state matches the requested outcome' })
  }

  return { runId: id(), mode, objective: ctx.question.trim(), specialist, delegation, nodes, approvalRequired: nodes.some(node => node.requiresApproval), policy: 'Avenize-native-first; bounded delegation; Sarah adjudicates; specialists never execute state changes; evidence before completion claims' }
}

export function nextRunnableNodes(plan: SarahPlan, status: Record<string, SarahNodeStatus>) {
  return plan.nodes.filter(node => { if (status[node.id] && status[node.id] !== 'pending') return false; return node.dependsOn.every(dep => status[dep] === 'verified' || status[dep] === 'partially_verified') })
}
export function isPlanComplete(plan: SarahPlan, status: Record<string, SarahNodeStatus>) { return plan.nodes.every(node => ['verified', 'partially_verified', 'not_executed'].includes(status[node.id])) }
export function hasBlockingFailure(plan: SarahPlan, status: Record<string, SarahNodeStatus>) { return plan.nodes.some(node => ['blocked', 'failed'].includes(status[node.id])) }
