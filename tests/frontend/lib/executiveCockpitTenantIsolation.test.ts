import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const source = readFileSync('src/pages/ExecutiveCockpit.tsx', 'utf8')
const loadEffect = source.slice(source.indexOf('  useEffect(() => {'), source.indexOf('\n  const metrics = useMemo'))
// Extract a bounded region from a named declaration. Anchoring on a comment is
// unreliable: '// §J impact simulator' also appears earlier in the file, so
// slice(start, earlierIndex) silently yields '' and the assertions then either
// pass vacuously or fail on a correct implementation.
const fnBody = (decl) => {
  const i = source.indexOf(decl)
  return i === -1 ? '' : source.slice(i, i + 700)
}
const segmentAction = fnBody('const switchSegment = useCallback')
const impactAction = fnBody('const runImpact = useCallback')
const deriveMetrics = source.slice(source.indexOf('function deriveMetrics'), source.indexOf('function MetricCard'))

describe('Executive Cockpit tenant isolation', () => {
  it('uses the selected business workspace', () => {
    expect(source).toContain("import { useBusiness } from '../lib/BusinessContext'")
    expect(source).toContain('const bid = activeBusinessId ?? staff?.business_id ?? null')
  })

  it('scopes every direct business-data query to the active business', () => {
    expect(loadEffect).toContain(".from('transactions').select('total, type, created_at').eq('business_id', bid)")
    expect(loadEffect).toContain(".from('deals').select('value, stage, expected_close').eq('business_id', bid)")
    expect(loadEffect).toContain(".from('staff').select('id, active, is_active, department').eq('business_id', bid)")
  })

  it('clears previous tenant data before loading another workspace', () => {
    expect(loadEffect).toContain('setData(null); setGoverned([]); setRecommendations([]); setHealth(null)')
    expect(loadEffect).toContain('setImpactRunning(false)')
  })

  it('does not accept segment or impact results after a workspace switch', () => {
    expect(segmentAction.length).toBeGreaterThan(0)
    expect(impactAction.length).toBeGreaterThan(0)
    expect(segmentAction).toContain('activeBusinessRef.current !== businessId')
    expect(impactAction).toContain('activeBusinessRef.current !== businessId')
  })

  it('counts staff as active only when neither active flag is false', () => {
    expect(deriveMetrics).toContain('s.active !== false && s.is_active !== false')
  })
})
