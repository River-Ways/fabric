/**
 * Performance-review column contract.
 *
 * The live `performance_reviews` table is narrower than the canonical
 * migrations: it carries only `id, staff_id, review_period, rating_overall,
 * strengths, improvements, created_at`. The form historically wrote
 * `reviewer_id`, the four extra ratings and the two goals columns, so every
 * save failed with 42703 and the review was silently lost.
 *
 * The base columns below exist in BOTH the live and the canonical shape, so
 * they are always safe to write. Everything else is optional and is written
 * only when the capability probe confirms the column exists — the field is
 * disabled in the UI rather than being silently discarded.
 */

export const REVIEW_BASE_COLUMNS = [
  'staff_id',
  'review_period',
  'rating_overall',
  'strengths',
  'improvements',
] as const

export const REVIEW_OPTIONAL_COLUMNS = [
  'reviewer_id',
  'rating_quality',
  'rating_productivity',
  'rating_communication',
  'rating_teamwork',
  'goals_achieved',
  'goals_next_period',
] as const

export type ReviewOptionalColumn = (typeof REVIEW_OPTIONAL_COLUMNS)[number]

/** Per-optional-column availability, as discovered by the capability probe. */
export type ReviewCapabilities = Record<ReviewOptionalColumn, boolean>

/** Conservative default: assume nothing optional exists until probed. */
export const NO_REVIEW_CAPABILITIES: ReviewCapabilities = Object.fromEntries(
  REVIEW_OPTIONAL_COLUMNS.map((c) => [c, false]),
) as ReviewCapabilities

export interface ReviewFormValues {
  staff_id: string
  reviewer_id: string
  review_period: string
  rating_overall: number
  rating_quality: number
  rating_productivity: number
  rating_communication: number
  rating_teamwork: number
  goals_achieved: string
  goals_next_period: string
  strengths: string
  improvements: string
}

function optionalValue(values: ReviewFormValues, column: ReviewOptionalColumn): unknown {
  switch (column) {
    case 'reviewer_id':
      return values.reviewer_id || null
    case 'rating_quality':
      return values.rating_quality
    case 'rating_productivity':
      return values.rating_productivity
    case 'rating_communication':
      return values.rating_communication
    case 'rating_teamwork':
      return values.rating_teamwork
    case 'goals_achieved':
      return values.goals_achieved || null
    case 'goals_next_period':
      return values.goals_next_period || null
  }
}

/**
 * Build the row actually sent to the database: always the base columns, plus
 * only the optional columns the probe confirmed. `omitted` lists optional
 * columns that carried a value but are not persisted, so the caller can report
 * the loss honestly instead of claiming a complete save.
 */
export function buildReviewPayload(
  values: ReviewFormValues,
  capabilities: ReviewCapabilities,
): { payload: Record<string, unknown>; omitted: ReviewOptionalColumn[] } {
  const payload: Record<string, unknown> = {
    staff_id: values.staff_id,
    review_period: values.review_period || null,
    rating_overall: values.rating_overall,
    strengths: values.strengths || null,
    improvements: values.improvements || null,
  }

  const omitted: ReviewOptionalColumn[] = []
  for (const column of REVIEW_OPTIONAL_COLUMNS) {
    const value = optionalValue(values, column)
    if (capabilities[column]) {
      payload[column] = value
    } else if (value !== null && value !== undefined && value !== '') {
      omitted.push(column)
    }
  }

  return { payload, omitted }
}

/** Columns that must be present in a read for the review list to render. */
export function buildReviewSelect(capabilities: ReviewCapabilities): string {
  const columns = ['*', 'staff:staff_id(full_name)']
  if (capabilities.reviewer_id) columns.push('reviewer:reviewer_id(full_name)')
  return columns.join(', ')
}

/** Human labels, so an unavailable field is named rather than silently gone. */
export const REVIEW_COLUMN_LABELS: Record<ReviewOptionalColumn, string> = {
  reviewer_id: 'Reviewer',
  rating_quality: 'Quality of Work',
  rating_productivity: 'Productivity',
  rating_communication: 'Communication',
  rating_teamwork: 'Teamwork',
  goals_achieved: 'Goals Achieved',
  goals_next_period: 'Goals for Next Period',
}

/** Success message that names any field the workspace could not store. */
export function omittedNotice(base: string, omitted: ReviewOptionalColumn[]): string {
  if (omitted.length === 0) return base
  const names = omitted.map((c) => REVIEW_COLUMN_LABELS[c]).join(', ')
  return `${base}, but these fields are not available on this workspace yet and were not saved: ${names}.`
}
