/** Privacy-first validator for Godmode customer feedback metadata. No persistence or network access. */
const allowed = new Set([
  'schema_version', 'feedback_id', 'received_at', 'source', 'source_record_ref',
  'category', 'severity', 'journey', 'summary_redacted', 'customer_impact',
  'recurrence_count', 'satisfaction_rating', 'status', 'owner_team',
])
const enums = {
  source: ['in_app_feedback', 'support_ticket', 'support_call', 'customer_interview', 'survey'],
  category: ['bug', 'usability', 'feature_request', 'onboarding', 'billing', 'reliability', 'security', 'other'],
  severity: ['low', 'medium', 'high', 'critical'],
  journey: ['discovery', 'signup', 'onboarding', 'workspace_setup', 'crm', 'projects', 'finance', 'hr', 'team_collaboration', 'meetings', 'automation', 'reporting', 'support', 'other'],
  customer_impact: ['blocked', 'degraded', 'confusing', 'request', 'positive'],
  status: ['new', 'triaged', 'planned', 'in_progress', 'resolved', 'wont_fix'],
  owner_team: ['customer_success', 'support', 'product', 'engineering', 'security', 'finance'],
}
const required = ['schema_version', 'feedback_id', 'received_at', 'source', 'category', 'severity', 'journey', 'summary_redacted', 'status']
const sensitivePatterns = [
  /[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}/i,
  /(?:\+?\d[\d ().-]{7,}\d)/,
  /\b(?:Bearer\s+|sk_live_|pk_live_|password\s*[:=]|api[_-]?key\s*[:=])/i,
]
export function validateFeedbackRecord(record) {
  const errors = []
  if (!record || typeof record !== 'object' || Array.isArray(record) || ![Object.prototype, null].includes(Object.getPrototypeOf(record))) return { valid: false, errors: ['record must be a plain object'] }
  for (const key of Object.keys(record)) if (!allowed.has(key)) errors.push(`unexpected field: ${key}`)
  for (const key of required) if (!Object.hasOwn(record, key)) errors.push(`missing field: ${key}`)
  if (record.schema_version !== 1) errors.push('schema_version must be 1')
  if (typeof record.feedback_id !== 'string' || !/^[A-Za-z0-9_-]{8,80}$/.test(record.feedback_id)) errors.push('feedback_id must be an opaque 8-80 character identifier')
  const dateTimePattern = /^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}(?:\\.\\d+)?(?:Z|[+-]\\d{2}:\\d{2})$/
  if (typeof record.received_at !== 'string' || !dateTimePattern.test(record.received_at) || Number.isNaN(Date.parse(record.received_at))) errors.push('received_at must be an RFC 3339 date-time')
  for (const [key, values] of Object.entries(enums)) if (Object.hasOwn(record, key) && !values.includes(record[key])) errors.push(`${key} is not an allowed value`)
  if (typeof record.summary_redacted !== 'string' || record.summary_redacted.trim().length < 8 || record.summary_redacted.length > 500) errors.push('summary_redacted must contain 8-500 characters')
  else if (sensitivePatterns.some((pattern) => pattern.test(record.summary_redacted))) errors.push('summary_redacted may contain personal data or credentials; redact it before intake')
  if (Object.hasOwn(record, 'source_record_ref') && (typeof record.source_record_ref !== 'string' || !/^[A-Za-z0-9_-]{1,120}$/.test(record.source_record_ref))) errors.push('source_record_ref must be an opaque identifier, not a URL')
  if (Object.hasOwn(record, 'recurrence_count') && (!Number.isInteger(record.recurrence_count) || record.recurrence_count < 1 || record.recurrence_count > 1000000)) errors.push('recurrence_count must be an integer from 1 to 1000000')
  if (Object.hasOwn(record, 'satisfaction_rating') && (!Number.isInteger(record.satisfaction_rating) || record.satisfaction_rating < 1 || record.satisfaction_rating > 5)) errors.push('satisfaction_rating must be an integer from 1 to 5')
  return { valid: errors.length === 0, errors }
}
