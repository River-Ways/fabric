/** Validate aggregate-only customer journey metrics. No customer-level data is accepted or stored. */
const allowed = new Set([
  'schema_version', 'metric_id', 'period_start', 'period_end', 'journey', 'source',
  'sample_size', 'attempts', 'completions', 'failures', 'median_duration_seconds',
  'p95_duration_seconds', 'definition_version',
])
const journeys = new Set(['discovery', 'signup', 'onboarding', 'workspace_setup', 'crm', 'projects', 'finance', 'hr', 'team_collaboration', 'meetings', 'automation', 'reporting', 'support', 'other'])
const sources = new Set(['product_analytics', 'support_analytics', 'synthetic_test'])
const dateTime = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2})$/
export function validateJourneyMetric(record) {
  const errors = []
  if (!record || typeof record !== 'object' || Array.isArray(record) || ![Object.prototype, null].includes(Object.getPrototypeOf(record))) return { valid: false, errors: ['record must be a plain object'] }
  for (const key of Object.keys(record)) if (!allowed.has(key)) errors.push(`unexpected field: ${key}`)
  const required = ['schema_version', 'metric_id', 'period_start', 'period_end', 'journey', 'source', 'sample_size', 'attempts', 'completions', 'failures']
  for (const key of required) if (!Object.hasOwn(record, key)) errors.push(`missing field: ${key}`)
  if (record.schema_version !== 1) errors.push('schema_version must be 1')
  if (typeof record.metric_id !== 'string' || !/^[A-Za-z0-9_-]{8,80}$/.test(record.metric_id)) errors.push('metric_id must be an opaque 8-80 character identifier')
  for (const key of ['period_start', 'period_end']) if (typeof record[key] !== 'string' || !dateTime.test(record[key]) || Number.isNaN(Date.parse(record[key]))) errors.push(`${key} must be an RFC 3339 date-time`)
  if (dateTime.test(record.period_start || '') && dateTime.test(record.period_end || '') && Date.parse(record.period_end) <= Date.parse(record.period_start)) errors.push('period_end must be later than period_start')
  if (!journeys.has(record.journey)) errors.push('journey is not an allowed value')
  if (!sources.has(record.source)) errors.push('source is not an allowed value')
  if (!Number.isInteger(record.sample_size) || record.sample_size < 10) errors.push('sample_size must be at least 10 to protect privacy')
  for (const key of ['attempts', 'completions', 'failures']) if (!Number.isInteger(record[key]) || record[key] < (key === 'attempts' ? 10 : 0)) errors.push(`${key} has an invalid count`)
  if (Number.isInteger(record.completions) && Number.isInteger(record.failures) && Number.isInteger(record.attempts) && record.completions + record.failures > record.attempts) errors.push('completions plus failures cannot exceed attempts')
  for (const key of ['median_duration_seconds', 'p95_duration_seconds']) if (Object.hasOwn(record, key) && (typeof record[key] !== 'number' || !Number.isFinite(record[key]) || record[key] < 0)) errors.push(`${key} must be a non-negative finite number`)
  if (typeof record.median_duration_seconds === 'number' && typeof record.p95_duration_seconds === 'number' && record.p95_duration_seconds < record.median_duration_seconds) errors.push('p95 duration cannot be lower than median duration')
  if (Object.hasOwn(record, 'definition_version') && (typeof record.definition_version !== 'string' || record.definition_version.length < 1 || record.definition_version.length > 40)) errors.push('definition_version must contain 1-40 characters')
  return { valid: errors.length === 0, errors }
}
