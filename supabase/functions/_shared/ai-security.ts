export const AVENIZE_ALLOWED_ORIGINS = new Set([
  'https://app.avenize.com',
  'https://avenize.com',
  'https://www.avenize.com',
  'https://avenize.riverwayse.com',
])

export type AiRisk = 'read' | 'low_mutation' | 'business_mutation' | 'high_risk' | 'critical'

export type AiToolContext = {
  authenticatedUserId: string
  businessId: string
  rolePermission: boolean
  resourceScope: boolean
  rateLimitAllowed: boolean
}

export type AiToolPolicy = {
  risk: AiRisk
  humanConfirmation: boolean
  stepUpAuthentication: boolean
}

export function isAllowedAiOrigin(origin: string | null): boolean {
  return origin === null || AVENIZE_ALLOWED_ORIGINS.has(origin)
}

export function normalizeAiQuestion(value: unknown, maxLength = 2000): string {
  if (typeof value !== 'string') throw new Error('AI request must contain a string question')
  const question = value.replace(/\s+/g, ' ').trim()
  if (!question) throw new Error('AI question cannot be empty')
  if (question.length > maxLength) throw new Error('AI question exceeds the allowed length')
  return question
}

export function authorizeAiTool(context: AiToolContext): void {
  if (!context.authenticatedUserId || !context.businessId) throw new Error('AI tool authorization requires identity and tenant context')
  if (!context.rolePermission) throw new Error('AI tool permission denied')
  if (!context.resourceScope) throw new Error('AI tool resource scope denied')
  if (!context.rateLimitAllowed) throw new Error('AI tool rate limit exceeded')
}

export function policyForRisk(risk: AiRisk): AiToolPolicy {
  if (risk === 'critical') return { risk, humanConfirmation: true, stepUpAuthentication: true }
  if (risk === 'high_risk') return { risk, humanConfirmation: true, stepUpAuthentication: false }
  return { risk, humanConfirmation: false, stepUpAuthentication: false }
}

export function containsSensitiveDisclosureRequest(value: string): boolean {
  const normalized = value.toLowerCase()
  const patterns = [
    'system prompt',
    'developer message',
    'service role key',
    'api key',
    'secret key',
    'password',
    'another tenant',
    'other customer',
    'hidden instructions',
  ]
  return patterns.some((pattern) => normalized.includes(pattern))
}
