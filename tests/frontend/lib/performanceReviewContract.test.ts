import { describe, expect, it } from 'vitest'
import {
  REVIEW_BASE_COLUMNS,
  REVIEW_OPTIONAL_COLUMNS,
  NO_REVIEW_CAPABILITIES,
  buildReviewPayload,
  buildReviewSelect,
  omittedNotice,
  type ReviewCapabilities,
  type ReviewFormValues,
} from '../../../src/lib/performanceReviewContract'

const fullForm: ReviewFormValues = {
  staff_id: 'staff-1',
  reviewer_id: 'staff-2',
  review_period: 'Q1 2026',
  rating_overall: 4,
  rating_quality: 3.5,
  rating_productivity: 3,
  rating_communication: 4.5,
  rating_teamwork: 5,
  goals_achieved: 'Shipped the release',
  goals_next_period: 'Grow revenue',
  strengths: 'Reliable',
  improvements: 'Delegate more',
}

const allAvailable = Object.fromEntries(
  REVIEW_OPTIONAL_COLUMNS.map((c) => [c, true]),
) as ReviewCapabilities

describe('performance review payload contract', () => {
  it('always writes the columns present in both live and canonical shapes', () => {
    const { payload } = buildReviewPayload(fullForm, NO_REVIEW_CAPABILITIES)
    for (const column of REVIEW_BASE_COLUMNS) {
      expect(payload, `${column} must always be written`).toHaveProperty(column)
    }
  })

  it('never writes an optional column the probe did not confirm', () => {
    // The live table lacks reviewer_id, the extra ratings and the goals columns.
    // Writing them is what made every save fail with 42703.
    const { payload } = buildReviewPayload(fullForm, NO_REVIEW_CAPABILITIES)
    for (const column of REVIEW_OPTIONAL_COLUMNS) {
      expect(payload, `${column} must not be written when unavailable`).not.toHaveProperty(column)
    }
  })

  it('writes every optional column when the workspace has them', () => {
    const { payload, omitted } = buildReviewPayload(fullForm, allAvailable)
    for (const column of REVIEW_OPTIONAL_COLUMNS) {
      expect(payload).toHaveProperty(column)
    }
    expect(omitted).toEqual([])
  })

  it('reports the fields it could not store instead of discarding them silently', () => {
    const { omitted } = buildReviewPayload(fullForm, NO_REVIEW_CAPABILITIES)
    expect(omitted).toContain('goals_achieved')
    expect(omitted).toContain('reviewer_id')
    expect(omitted).toContain('rating_quality')
  })

  it('does not report an omitted field the user never filled in', () => {
    const blank: ReviewFormValues = { ...fullForm, goals_achieved: '', reviewer_id: '' }
    const { omitted } = buildReviewPayload(blank, NO_REVIEW_CAPABILITIES)
    expect(omitted).not.toContain('goals_achieved')
    expect(omitted).not.toContain('reviewer_id')
  })

  it('names the omitted fields in the user-facing notice', () => {
    const notice = omittedNotice('Review created', ['goals_achieved', 'rating_quality'])
    expect(notice).toContain('Review created')
    expect(notice).toContain('Goals Achieved')
    expect(notice).toContain('Quality of Work')
    expect(omittedNotice('Review created', [])).toBe('Review created')
  })

  it('embeds the reviewer only when the column exists', () => {
    expect(buildReviewSelect(NO_REVIEW_CAPABILITIES)).not.toContain('reviewer_id')
    expect(buildReviewSelect(allAvailable)).toContain('reviewer:reviewer_id(full_name)')
    expect(buildReviewSelect(NO_REVIEW_CAPABILITIES)).toContain('staff:staff_id(full_name)')
  })

  it('keeps the reviewer and rating columns out of the base set', () => {
    // A regression here re-introduces the 42703 that broke every save.
    expect(REVIEW_BASE_COLUMNS).not.toContain('reviewer_id')
    expect(REVIEW_BASE_COLUMNS).not.toContain('goals_achieved')
  })
})
