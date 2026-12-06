import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const ROOT = join(__dirname, '..', '..', '..')
const src = readFileSync(join(ROOT, 'src/lib/humanBusinessLayerService.ts'), 'utf8')

describe('Human Business Layer read service', () => {
  it('uses the canonical business event ledger and an explicit tenant predicate', () => {
    expect(src).toContain("from('business_events')")
    expect(src).toContain(".eq('business_id', businessId)")
    expect(src).toContain(".select('id,business_id,event_type,occurred_at,entity_id,payload,source,processed,processing_error,confidence')")
    expect(src).toContain('adaptCanonicalBusinessEvents(rows)')
  })

  it('uses half-open time bounds and deterministic ordering', () => {
    expect(src).toContain(".gte('occurred_at', window.startAt)")
    expect(src).toContain(".lt('occurred_at', window.endAt)")
    expect(src).toContain(".order('occurred_at', { ascending: true })")
    expect(src).toContain(".order('id', { ascending: true })")
  })

  it('bounds the read and signals truncation instead of implying complete coverage', () => {
    expect(src).toContain('MAX_PERIOD_EVENTS = 1000')
    expect(src).toContain('.limit(MAX_PERIOD_EVENTS + 1)')
    expect(src).toContain('truncated: data.length > MAX_PERIOD_EVENTS')
  })

  it('distinguishes unavailable data from a period with no events', () => {
    expect(src).toContain("status: 'unavailable'")
    expect(src).toContain("status: 'loaded'")
    expect(src).toContain('No metrics have been inferred.')
  })

  it('contains no write or mutation operation', () => {
    expect(src).not.toMatch(/\.(insert|upsert|update|delete)\s*\(/)
    expect(src).not.toContain('.rpc(')
  })
})
