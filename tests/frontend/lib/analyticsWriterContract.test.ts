import { describe, expect, it } from 'vitest'
import { readdirSync, readFileSync, statSync } from 'node:fs'
import { join, resolve } from 'node:path'
import { buildAnalyticsRpcPayload } from '../../../src/lib/analytics'

const SRC = resolve(process.cwd(), 'src')

/** The ten-argument overload is the only one granted to `authenticated`. */
const CANONICAL_ARG_NAMES = [
  'p_business_id',
  'p_user_id',
  'p_event_name',
  'p_category',
  'p_page',
  'p_component',
  'p_action',
  'p_metadata',
  'p_duration_ms',
  'p_session_id',
].sort()

function sourceFiles(dir: string): string[] {
  return readdirSync(dir).flatMap((entry) => {
    const full = join(dir, entry)
    if (statSync(full).isDirectory()) return sourceFiles(full)
    return /\.(ts|tsx)$/.test(entry) ? [full] : []
  })
}

/** Comments mention the RPC by name; they are not call sites. */
function stripComments(source: string): string {
  return source.replace(/\/\*[\s\S]*?\*\//g, '').replace(/(^|[^:])\/\/[^\n]*/g, '$1')
}

describe('analytics writer contract', () => {
  it('sends exactly the ten canonical argument names', () => {
    const payload = buildAnalyticsRpcPayload({
      businessId: 'b',
      userId: 'u',
      eventName: 'e',
    })
    expect(Object.keys(payload).sort()).toEqual(CANONICAL_ARG_NAMES)
  })

  it('passes unused optional arguments as explicit nulls rather than omitting them', () => {
    const payload = buildAnalyticsRpcPayload({
      businessId: 'b',
      userId: 'u',
      eventName: 'e',
    })
    expect(payload.p_page).toBeNull()
    expect(payload.p_component).toBeNull()
    expect(payload.p_action).toBeNull()
    expect(payload.p_duration_ms).toBeNull()
    expect(payload.p_session_id).toBeNull()
    expect(payload.p_category).toBeNull()
  })

  it('defaults metadata to an object so the jsonb argument is never null', () => {
    expect(buildAnalyticsRpcPayload({ businessId: 'b', userId: 'u', eventName: 'e' }).p_metadata).toEqual({})
    expect(
      buildAnalyticsRpcPayload({ businessId: 'b', userId: 'u', eventName: 'e', metadata: { a: 1 } }).p_metadata,
    ).toEqual({ a: 1 })
  })

  it('preserves supplied values for every argument', () => {
    const payload = buildAnalyticsRpcPayload({
      businessId: 'biz',
      userId: 'usr',
      eventName: 'evt',
      category: 'cat',
      page: '/p',
      component: 'C',
      action: 'A',
      metadata: { k: 'v' },
      durationMs: 12,
      sessionId: 'sess',
    })
    expect(payload).toEqual({
      p_business_id: 'biz',
      p_user_id: 'usr',
      p_event_name: 'evt',
      p_category: 'cat',
      p_page: '/p',
      p_component: 'C',
      p_action: 'A',
      p_metadata: { k: 'v' },
      p_duration_ms: 12,
      p_session_id: 'sess',
    })
  })

  it('every record_analytics_event call site sends the canonical argument set', () => {
    const offenders: string[] = []

    for (const file of sourceFiles(SRC)) {
      const text = stripComments(readFileSync(file, 'utf8'))
      const suppliesCanonicalSomewhere = text.includes('p_page:') && text.includes('p_session_id:')

      let index = text.indexOf('record_analytics_event')
      while (index !== -1) {
        const window = text.slice(index, index + 600)
        const usesBuilder = window.includes('buildAnalyticsRpcPayload')
        // An inline object literal is the shape that can silently be too short.
        const inlineLiteral = window.includes('p_business_id:')
        const tooShort = inlineLiteral && !window.includes('p_page:')
        // A pre-built payload variable is fine when the file defines the full set.
        const passesVariable = !inlineLiteral && !usesBuilder && /record_analytics_event['"]\s*,\s*[A-Za-z_$]/.test(window)

        if (tooShort || (passesVariable && !suppliesCanonicalSomewhere)) {
          offenders.push(`${file.replace(SRC, 'src')}: ${window.split('\n')[0].trim().slice(0, 90)}`)
        }
        index = text.indexOf('record_analytics_event', index + 1)
      }
    }

    // A five-argument call compiles and looks correct but is service_role-only,
    // so it fails at runtime with "permission denied for function".
    expect(offenders).toEqual([])
  })
})
