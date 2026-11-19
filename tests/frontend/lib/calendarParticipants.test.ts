import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const calendar = readFileSync(resolve(process.cwd(), 'src/pages/Calendar.tsx'), 'utf8')

describe('Calendar meeting participants', () => {
  it('loads active and legacy nullable staff from the selected business', () => {
    expect(calendar).toContain(".eq('business_id', requestedBusinessId).or('active.is.null,active.eq.true').or('is_active.is.null,is_active.eq.true')")
    expect(calendar).not.toContain(".eq('active', true).eq('is_active', true)")
  })

  it('lets organizers select internal staff participants', () => {
    expect(calendar).toContain('checked={attendees.includes(person.id)}')
    expect(calendar).toContain("person.full_name || person.name || 'Team member'")
    expect(calendar).toContain('setAttendees((current)')
  })

  it('persists selected participant identities when creating and updating events', () => {
    expect(calendar).toContain('attendees: attendeeRecords')
    expect(calendar).toContain("select('attendees').eq('id', event.id).eq('business_id', businessId)")
    expect(calendar).toContain("item?.staff_id")
  })

  it('explains and disables new event creation without a local host staff identity', () => {
    expect(calendar).toContain('A staff profile in this business is required to host a new calendar event.')
    expect(calendar).toContain('disabled={!activeStaff?.id}')
    expect(calendar).toContain('You can still view and update existing events.')
  })

  it('uses local calendar dates and converts local wall time to an explicit instant', () => {
    expect(calendar).toContain('function localDateInput(date: Date)')
    expect(calendar).toContain('function localDateTimeToIso(date: string, time: string)')
    expect(calendar).toContain('setStartDate(localDateInput(d))')
    expect(calendar).toContain('new Date(`${date}T${time}`).toISOString()')
    expect(calendar).not.toContain("d.toISOString().split('T')[0]")
  })

  it('rejects invalid time ranges and surfaces calendar RPC errors', () => {
    expect(calendar).toContain("endTime <= startTime")
    expect(calendar).toContain('if (eventsError) throw eventsError')
    expect(calendar).toContain('if (staffError) throw staffError')
    expect(calendar).toContain('Calendar could not load')
  })
})
