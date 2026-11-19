import test from 'node:test'
import assert from 'node:assert/strict'
import { validateFeedbackRecord } from '../scripts/godmode-feedback-contract.mjs'

const validRecord = () => ({
  schema_version: 1,
  feedback_id: 'fbk_12345678',
  received_at: '2026-11-19T12:00:00.000Z',
  source: 'in_app_feedback',
  source_record_ref: 'ticket_123456',
  category: 'usability',
  severity: 'medium',
  journey: 'onboarding',
  summary_redacted: 'Users cannot find the invite action.',
  customer_impact: 'degraded',
  recurrence_count: 3,
  satisfaction_rating: 2,
  status: 'new',
  owner_team: 'customer_success',
})

test('accepts privacy-safe feedback metadata', () => {
  assert.deepEqual(validateFeedbackRecord(validRecord()), { valid: true, errors: [] })
})

test('rejects raw message bodies and unknown fields', () => {
  const record = validRecord()
  record.message_body = 'Customer message'
  assert.equal(validateFeedbackRecord(record).valid, false)
})

test('rejects email addresses and credentials in redacted summaries', () => {
  for (const summary of ['Email jane@example.com cannot sign in.', 'Bearer abcdefghijklmnop cannot authenticate.']) {
    const result = validateFeedbackRecord({ ...validRecord(), summary_redacted: summary })
    assert.equal(result.valid, false)
  }
})

test('rejects direct phone numbers in summaries', () => {
  const result = validateFeedbackRecord({ ...validRecord(), summary_redacted: 'Call +1 415 555 0134 for this issue.' })
  assert.equal(result.valid, false)
})

test('rejects unknown category and invalid satisfaction rating', () => {
  const result = validateFeedbackRecord({ ...validRecord(), category: 'misc', satisfaction_rating: 8 })
  assert.equal(result.valid, false)
})

test('requires opaque source references instead of URLs', () => {
  const result = validateFeedbackRecord({ ...validRecord(), source_record_ref: 'https://support.example.com/ticket/123' })
  assert.equal(result.valid, false)
})

test('rejects malformed and incomplete records', () => {
  assert.equal(validateFeedbackRecord(null).valid, false)
  assert.equal(validateFeedbackRecord({ schema_version: 1 }).valid, false)
})

test('requires strict RFC 3339 timestamps with a timezone', () => {
  for (const received_at of ['2026-11-19', 'November 19, 2026', '2026-11-19T12:00:00', 'not-a-date']) {
    assert.equal(validateFeedbackRecord({ ...validRecord(), received_at }).valid, false)
  }
})

test('rejects inherited fields and non-plain objects', () => {
  const inherited = Object.create({ schema_version: 1 })
  assert.equal(validateFeedbackRecord(inherited).valid, false)
  assert.equal(validateFeedbackRecord(new Date()).valid, false)
})
