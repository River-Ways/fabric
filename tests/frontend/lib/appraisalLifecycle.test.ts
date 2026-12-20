import { describe, it, expect } from 'vitest'
import {
  ACKNOWLEDGEMENT_STATES,
  CORRECTABLE_FIELDS,
  acknowledgementLabel,
  acknowledgementRequiresReason,
  availableActions,
  correctionDiff,
  normaliseAcknowledgement,
  statusLabel,
} from '../../../src/lib/appraisalLifecycle'

const SUBJECT = 'staff-subject'
const REVIEWER = 'staff-reviewer'

const review = (overrides: Record<string, unknown> = {}) => ({
  id: 'review-1',
  staff_id: SUBJECT,
  reviewer_id: REVIEWER,
  status: 'pending',
  acknowledgement_state: 'pending',
  ...overrides,
})

describe('appraisal lifecycle — who may do what', () => {
  it('offers the subject a self-assessment only while the review is untouched', () => {
    expect(availableActions(review(), { staffId: SUBJECT, role: 'staff' })).toEqual([
      'submit_self',
    ])
    expect(
      availableActions(review({ status: 'self_review' }), { staffId: SUBJECT, role: 'staff' }),
    ).toEqual([])
  })

  it('lets the reviewer move a review to manager review', () => {
    expect(availableActions(review(), { staffId: REVIEWER, role: 'staff' })).toContain(
      'submit_manager',
    )
    expect(
      availableActions(review({ status: 'self_review' }), { staffId: REVIEWER, role: 'staff' }),
    ).toContain('submit_manager')
  })

  it('lets a manager act on a review they do not own', () => {
    expect(
      availableActions(review({ status: 'manager_review' }), {
        staffId: 'someone-else',
        role: 'manager',
      }),
    ).toContain('sign_off')
  })

  it('does not offer sign-off to an unrelated employee', () => {
    expect(
      availableActions(review({ status: 'manager_review' }), {
        staffId: 'unrelated',
        role: 'staff',
      }),
    ).toEqual([])
  })

  it('gives acknowledgement to the subject only', () => {
    expect(
      availableActions(review({ status: 'completed' }), { staffId: SUBJECT, role: 'staff' }),
    ).toEqual(['acknowledge'])
    expect(
      availableActions(review({ status: 'completed' }), { staffId: REVIEWER, role: 'manager' }),
    ).not.toContain('acknowledge')
  })

  it('does not let a manager correct a review', () => {
    expect(
      availableActions(review({ status: 'completed' }), { staffId: REVIEWER, role: 'manager' }),
    ).not.toContain('correct')
  })

  it('does not let an owner correct their own appraisal', () => {
    // Conflict of interest: the role allows correction, the subject forbids it.
    expect(
      availableActions(review({ status: 'completed' }), { staffId: SUBJECT, role: 'owner' }),
    ).toEqual(['acknowledge'])
  })

  it('does not let anyone correct a review that is still in progress', () => {
    expect(
      availableActions(review({ status: 'manager_review' }), {
        staffId: 'someone-else',
        role: 'admin',
      }),
    ).not.toContain('correct')
  })

  it('offers nothing to a foreign employee', () => {
    expect(availableActions(review(), { staffId: 'stranger', role: 'staff' })).toEqual([])
    expect(availableActions(review(), {})).toEqual([])
  })

  it('treats an unknown status as pending rather than as completed', () => {
    expect(
      availableActions(review({ status: 'something-new' }), { staffId: SUBJECT, role: 'staff' }),
    ).toEqual(['submit_self'])
  })
})

describe('appraisal lifecycle — correction diff', () => {
  it('returns only the fields that changed', () => {
    const diff = correctionDiff(
      { rating_overall: 4, strengths: 'Reliable', improvements: 'None' },
      { rating_overall: 3, strengths: 'Reliable', improvements: 'None' },
    )
    expect(diff).toEqual({ rating_overall: 3 })
  })

  it('ignores fields outside the server whitelist', () => {
    const diff = correctionDiff(
      { rating_overall: 4 },
      { rating_overall: 4, salary: 900000, business_id: 'other' },
    )
    expect(diff).toEqual({})
    expect(CORRECTABLE_FIELDS as readonly string[]).not.toContain('salary')
  })

  it('treats a cleared text field as null, not as an empty string', () => {
    expect(correctionDiff({ strengths: 'Good' }, { strengths: '   ' })).toEqual({
      strengths: null,
    })
  })

  it('does not report a change when nothing changed', () => {
    const row = { rating_overall: 3, goals: 'Ship the release' }
    expect(correctionDiff(row, { ...row })).toEqual({})
  })
})

describe('appraisal lifecycle — acknowledgement is not agreement', () => {
  it('requires a stated reason for a reservation or a refusal', () => {
    expect(acknowledgementRequiresReason('acknowledged')).toBe(false)
    expect(acknowledgementRequiresReason('acknowledged_with_reservations')).toBe(true)
    expect(acknowledgementRequiresReason('declined')).toBe(true)
  })

  it('offers exactly the three response states the server accepts', () => {
    expect(ACKNOWLEDGEMENT_STATES).toEqual([
      'acknowledged',
      'acknowledged_with_reservations',
      'declined',
    ])
  })

  it('names acknowledgement without implying assent', () => {
    expect(acknowledgementLabel('acknowledged')).toBe('Acknowledged')
    expect(acknowledgementLabel('acknowledged_with_reservations')).toContain('reservations')
    expect(acknowledgementLabel(undefined)).toBe('Awaiting response')
    expect(normaliseAcknowledgement('nonsense')).toBe('pending')
  })

  it('labels every lifecycle state', () => {
    for (const status of [
      'pending',
      'self_review',
      'manager_review',
      'calibration',
      'completed',
      'cancelled',
    ]) {
      expect(statusLabel(status)).not.toBe('')
    }
  })
})
