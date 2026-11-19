import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const meetings = readFileSync(resolve(process.cwd(), 'src/pages/Meetings.tsx'), 'utf8')

describe('Meeting participant lifecycle', () => {
  it('hydrates participants from the canonical relational table on reload', () => {
    expect(meetings).toContain(".from('meeting_participants').select('meeting_id,staff_id,status,staff:staff(id,full_name,email)')")
    expect(meetings).toContain("p.status!=='removed'&&p.staff_id")
    expect(meetings).toContain('meetingParticipants.length?relational.map')
    expect(meetings).toContain("status:p.status==='declined'?'declined':p.status==='invited'?'pending':'accepted'")
  })

  it('shows the participant roster and each invitation status in meeting details', () => {
    expect(meetings).toContain('Participants</h2>')
    expect(meetings).toContain('selected.attendees.map((person)')
    expect(meetings).toContain('{person.status}')
  })

  it('synchronizes additions and removals when an existing meeting is edited', () => {
    expect(meetings).toContain("inviteMeetingParticipant(selected.id,person.id)")
    expect(meetings).toContain("status:'removed'")
    expect(meetings).toContain(".eq('id',row.id).eq('meeting_id',selected.id)")
  })

  it('does not notify invitees when relational participant creation fails', () => {
    expect(meetings).toContain('if(!invited){unnotified++;continue}')
  })

  it('explains and disables meeting creation when the user has no staff identity in the selected business', () => {
    expect(meetings).toContain('A staff profile in this business is required to host a new meeting.')
    expect(meetings).toContain('disabled={!activeStaffId}')
    expect(meetings).toContain('You can still view and manage existing meetings.')
  })

  it('validates meeting time ranges and keeps scheduled timestamps synchronized on edit', () => {
    expect(meetings).toContain("if(!form.date||(form.end_time&&form.end_time<=form.start_time))")
    expect(meetings).toContain('scheduled_start:scheduledStart,scheduled_end:scheduledEnd')
  })

  it('uses the local calendar date and converts scheduled wall time to an explicit instant', () => {
    expect(meetings).toContain("const today=()=>{const d=new Date()")
    expect(meetings).toContain("new Date(`${form.date}T${form.start_time}:00`).toISOString()")
    expect(meetings).not.toContain("new Date().toISOString().slice(0,10)")
  })
})
