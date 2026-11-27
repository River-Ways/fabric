import test from 'node:test'
import assert from 'node:assert/strict'
import { validateJourneyMetric } from '../scripts/godmode-journey-metrics.mjs'

const validMetric = () => ({
  schema_version: 1,
  metric_id: 'journey_123456',
  period_start: '2026-11-01T00:00:00.000Z',
  period_end: '2026-11-08T00:00:00.000Z',
  journey: 'onboarding',
  source: 'product_analytics',
  sample_size: 25,
  attempts: 40,
  completions: 32,
  failures: 5,
  median_duration_seconds: 180,
  p95_duration_seconds: 420,
  definition_version: 'onboarding-v1',
})

test('accepts aggregate journey metrics above the privacy threshold', () => {
  assert.deepEqual(validateJourneyMetric(validMetric()), { valid: true, errors: [] })
})

test('rejects samples below the privacy threshold', () => {
  assert.equal(validateJourneyMetric({ ...validMetric(), sample_size: 9 }).valid, false)
})

test('rejects customer-level identifiers and unknown fields', () => {
  assert.equal(validateJourneyMetric({ ...validMetric(), customer_id: 'customer-123' }).valid, false)
})

test('rejects invalid period order and loose timestamps', () => {
  assert.equal(validateJourneyMetric({ ...validMetric(), period_end: '2026-10-01T00:00:00Z' }).valid, false)
  assert.equal(validateJourneyMetric({ ...validMetric(), period_start: 'November 1 2026' }).valid, false)
})

test('rejects impossible completion and failure totals', () => {
  assert.equal(validateJourneyMetric({ ...validMetric(), completions: 35, failures: 8 }).valid, false)
})

test('rejects negative or non-finite durations', () => {
  assert.equal(validateJourneyMetric({ ...validMetric(), median_duration_seconds: -1 }).valid, false)
  assert.equal(validateJourneyMetric({ ...validMetric(), p95_duration_seconds: Infinity }).valid, false)
})

test('p95 duration cannot be lower than median duration', () => {
  assert.equal(validateJourneyMetric({ ...validMetric(), median_duration_seconds: 300, p95_duration_seconds: 200 }).valid, false)
})

test('rejects malformed records and unknown journey sources', () => {
  assert.equal(validateJourneyMetric(null).valid, false)
  assert.equal(validateJourneyMetric({ ...validMetric(), journey: 'secret-customer' }).valid, false)
  assert.equal(validateJourneyMetric({ ...validMetric(), source: 'unapproved' }).valid, false)
})
