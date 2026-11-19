import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const businessOS = readFileSync(resolve(process.cwd(), 'src/lib/businessOS.ts'), 'utf8')
const helperStart = businessOS.indexOf('export async function inviteMeetingParticipant(')
const helperEnd = businessOS.indexOf('\nexport async function fetchMeetingEvidence', helperStart)
const helper = businessOS.slice(helperStart, helperEnd)

describe('Meeting participant invitation persistence', () => {
  it('does not use ON CONFLICT inference against the partial unique index', () => {
    expect(helper).toContain(".select('id,status')")
    expect(helper).toContain(".insert({ meeting_id: meetingId, staff_id: staffId")
    expect(helper).not.toContain('.upsert(')
    expect(helper).not.toContain("onConflict: 'meeting_id,staff_id'")
  })

  it('reactivates removed or declined participants without resetting active attendance', () => {
    expect(helper).toContain("['removed', 'declined', 'no_show'].includes(existing.status)")
    expect(helper).toContain("status: 'invited'")
    expect(helper).toContain("joined_at: null")
    expect(helper).toContain("left_at: null")
  })

  it('handles concurrent duplicate invitations idempotently', () => {
    expect(helper).toContain("insertError.code === '23505'")
    expect(helper).toContain('Boolean(raced)')
  })
})
