import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const handoffsPage = readFileSync(
  new URL('../../../src/pages/Handoffs.tsx', import.meta.url),
  'utf8',
)

describe('handoff follow-up contract', () => {
  it('offers a follow-up only to the original sender of a declined handoff', () => {
    expect(handoffsPage).toContain("item.status === 'declined' && item.from_staff_id === staff?.id")
    expect(handoffsPage).toContain('Create follow-up')
  })

  it('creates a new handoff from preserved context and linked-record data', () => {
    expect(handoffsPage).toContain('const startFollowUp = (item: Handoff) => {')
    expect(handoffsPage).toContain('context: item.context')
    expect(handoffsPage).toContain('entity_type: item.entity_type ||')
    expect(handoffsPage).toContain('entity_id: item.entity_id ||')
    expect(handoffsPage).toContain("deadline: ''")
    expect(handoffsPage).toContain('setShowCreate(true)')
  })

  it('keeps the original decline record and reason unchanged', () => {
    const followUp = handoffsPage.slice(
      handoffsPage.indexOf('const startFollowUp'),
      handoffsPage.indexOf('const transition'),
    )
    expect(followUp).not.toContain('.update(')
    expect(followUp).not.toContain('decline_reason:')
  })
})
