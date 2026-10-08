export type SarahSpecialist =
  | 'business-intelligence'
  | 'finance'
  | 'sales'
  | 'crm'
  | 'hr'
  | 'operations'
  | 'marketing'
  | 'meetings'
  | 'customer-service'
  | 'platform'

export type SarahDelegationPacket = {
  specialist: SarahSpecialist
  objective: string
  allowedInputs: string[]
  expectedOutput: string
  evidenceRequired: string[]
  forbiddenActions: string[]
}

const hasAny = (value: string, terms: string[]) => terms.some(term => value.includes(term))

export function routeSarahSpecialist(question: string): SarahSpecialist {
  const q = question.toLowerCase()
  if (hasAny(q, ['refund', 'invoice', 'cash', 'cashflow', 'cash flow', 'expense', 'profit', 'revenue', 'payment', 'budget', 'finance'])) return 'finance'
  if (hasAny(q, ['lead', 'deal', 'pipeline', 'sales', 'quote', 'order', 'prospect', 'conversion'])) return 'sales'
  // Specific service intent must win over the generic 'customer'/'contact' terms
  // below: a complaint is a service matter, not a relationship matter, and the
  // customer-service specialist exists for exactly this. Only unambiguous
  // service terms are promoted here — broad ones ('help', 'issue', 'problem')
  // stay in the fallback branch so they cannot shadow hr/operations.
  if (hasAny(q, ['complaint', 'ticket', 'support', 'refund request'])) return 'customer-service'
  if (hasAny(q, ['customer', 'client', 'contact', 'crm', 'follow up', 'follow-up'])) return 'crm'
  if (hasAny(q, ['employee', 'staff', 'leave', 'attendance', 'payroll', 'hr', 'hiring', 'recruit'])) return 'hr'
  if (hasAny(q, ['task', 'project', 'workflow', 'process', 'operations', 'operational', 'capacity'])) return 'operations'
  if (hasAny(q, ['marketing', 'campaign', 'advert', 'ads', 'content', 'brand', 'acquisition'])) return 'marketing'
  if (hasAny(q, ['meeting', 'transcript', 'minutes', 'agenda', 'recording'])) return 'meetings'
  if (hasAny(q, ['support', 'ticket', 'complaint', 'issue', 'problem', 'help', 'refund request'])) return 'customer-service'
  if (hasAny(q, ['ui review', 'user interface', 'interface review', 'imagery', 'product image', 'product imagery', 'visual review', 'visual regression', 'responsive review', 'accessibility review', 'browser review', 'chrome review', 'screenshot review'])) return 'platform'
  if (hasAny(q, ['bug', 'error', 'deployment', 'security', 'github', 'vercel', 'supabase', 'system', 'platform'])) return 'platform'
  return 'business-intelligence'
}

export function createSarahDelegationPacket(specialist: SarahSpecialist, objective: string): SarahDelegationPacket {
  const output: Record<SarahSpecialist, string> = {
    'business-intelligence': 'business findings, decision signals, and evidence',
    finance: 'financial facts, variances, cash risks, and evidence',
    sales: 'pipeline findings, conversion signals, and commercial next actions',
    crm: 'customer/account findings, relationship signals, and follow-up actions',
    hr: 'people/workforce findings and policy-safe recommendations',
    operations: 'workflow, capacity, task, and execution findings',
    marketing: 'campaign, acquisition, attribution, and growth findings',
    meetings: 'meeting facts, decisions, actions, and evidence',
    'customer-service': 'customer issue classification, resolution path, and evidence',
    platform: 'system health, engineering findings, and verification evidence',
  }

  return {
    specialist,
    objective: objective.trim(),
    allowedInputs: ['verified user intent', 'minimum relevant Avenize business data', 'authorized business context'],
    expectedOutput: output[specialist],
    evidenceRequired: ['source record or metric for every material claim', 'explicit uncertainty when evidence is incomplete'],
    forbiddenActions: ['invent facts', 'expand scope beyond the objective', 'execute state changes directly', 'bypass Avenize permissions or approval policy'],
  }
}
