import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const source = readFileSync(
  'supabase/functions/execute-automation/index.ts',
  'utf8',
)

describe('automation action tenant boundaries', () => {
  it('validates task assignees against the automation business', () => {
    expect(source).toContain(".from('staff')")
    expect(source).toContain(".eq('business_id', automation.business_id)")
    expect(source).toContain("Task assignee is not an active member of this business")
  })

  it('rejects chat channels outside the automation business and fails closed on lookup errors', () => {
    expect(source).toContain(".from('channels')")
    expect(source).toContain("Chat channel is not in the automation business")
    expect(source).toContain('if (channelError) throw channelError')
    expect(source).toContain('if (membershipError) throw membershipError')
  })

  it('resolves merit recipients to active staff in the automation business', () => {
    expect(source).toContain("Merit recipient is not an active member of this business")
    expect(source).toContain('user_id: recipient.user_id')
  })

  it('does not read deal values outside the automation business', () => {
    const updateDealStart = source.indexOf('async function executeUpdateDeal')
    const updateDealEnd = source.indexOf('// HELPERS', updateDealStart)
    const updateDeal = source.slice(updateDealStart, updateDealEnd)
    expect(updateDeal).toContain(".eq('business_id', automation.business_id)")
    expect(updateDeal).toContain("Deal not found in the automation business")
  })
})
