import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..')
const meetings = readFileSync(resolve(root, 'src/pages/Meetings.tsx'), 'utf8')
const create = meetings.slice(
  meetings.indexOf('const create=async()=>'),
  meetings.indexOf('const update=async()=>'),
)

describe('meeting participant invitation persistence', () => {
  it('does not notify or display an attendee when the participant row failed to persist', () => {
    expect(create).toContain('const invited=await inviteMeetingParticipant(mid,a.id)')
    expect(create).toMatch(/if\(!invited\)\{inviteFailures\+\+;continue\}/)
    expect(create.indexOf('if(!invited)')).toBeLessThan(
      create.indexOf("from('notifications').insert"),
    )
    expect(create).toContain('invitedAttendees.push(a)')
    expect(create).toContain('attendees:invitedAttendees')
    expect(create).not.toContain('attendees:invitees')
  })

  it('reports participant persistence failures separately from notification failures', () => {
    expect(create).toContain('if(inviteFailures)warnings.push(')
    expect(create).toContain('if(unnotified)warnings.push(')
    expect(create).toContain('else await load()')
  })
})

const businessOS = readFileSync(resolve(root, 'src/lib/businessOS.ts'), 'utf8')
const inviteHelper = businessOS.slice(
  businessOS.indexOf('export async function inviteMeetingParticipant'),
  businessOS.indexOf('export async function fetchMeetingEvidence'),
)

describe('meeting invitation evidence contract', () => {
  it('uses the atomic server RPC rather than writing participant rows directly', () => {
    expect(inviteHelper).toContain("supabase.rpc('invite_meeting_participant'")
    expect(inviteHelper).toContain('p_meeting_id: meetingId')
    expect(inviteHelper).toContain('p_staff_id: staffId')
    expect(inviteHelper).toContain('return data === true')
    expect(inviteHelper).not.toContain(".from('meeting_participants')")
  })
})
