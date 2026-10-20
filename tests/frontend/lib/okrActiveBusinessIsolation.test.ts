import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const source = readFileSync('src/pages/OKR.tsx', 'utf8')
const page = source.slice(source.indexOf('export default function OKRPage'), source.indexOf('function ObjectiveRow'))
const objectiveModal = source.slice(source.indexOf('function ObjectiveModal'), source.indexOf('function KeyResultModal'))
const keyResultModal = source.slice(source.indexOf('function KeyResultModal'), source.length)

describe('OKR active-business isolation', () => {
  it('uses the selected business workspace', () => {
    expect(source).toContain("import { useBusiness } from '../lib/BusinessContext'")
    expect(page).toContain('const bid = activeBusinessId ?? staff?.business_id ?? null')
  })

  it('scopes objective, key result, staff and KPI reads to the active business', () => {
    expect(page).toContain(".from('strategic_objectives').select('*').eq('business_id', businessId)")
    expect(page).toContain(".from('key_results').select('*').eq('business_id', businessId)")
    expect(page).toContain(".from('staff').select('id, full_name').eq('business_id', businessId)")
    expect(page).toContain(".from('kpi_metrics').select('metric_key').eq('business_id', businessId)")
  })

  it('reports read failures and discards stale workspace results', () => {
    expect(page).toContain('const failure = objResult.error || krResult.error || staffResult.error || metricResult.error')
    expect(page).toContain('activeBusinessRef.current !== businessId')
  })

  it('scopes key-result updates and objective deletion to the active business', () => {
    expect(page).toContain(".update(patch).eq('id', id).eq('business_id', businessId)")
    expect(page).toContain(".delete().eq('id', obj.id).eq('business_id', businessId)")
  })

  it('keys creation modals to workspace and objective identity', () => {
    expect(page).toContain('<ObjectiveModal key={bid} businessId={bid}')
    expect(page).toContain('<KeyResultModal key={`${bid}:${showKrModal}`}')
    expect(objectiveModal).toContain('staffList.some(member => member.id === ownerId)')
  })

  it('rejects non-finite key-result values and unavailable workspace metrics', () => {
    expect(keyResultModal).toContain('Number.isFinite(startValue) || !Number.isFinite(targetValue)')
    expect(keyResultModal).toContain('availableMetrics.includes(metricKey)')
  })
})
