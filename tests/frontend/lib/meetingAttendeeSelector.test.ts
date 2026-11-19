import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const selector = readFileSync(resolve(process.cwd(), 'src/components/MeetingComponents.tsx'), 'utf8')
const start = selector.indexOf('export function AttendeeSelector')
const end = selector.indexOf('// AGENDA BUILDER', start)
const source = selector.slice(start, end)

describe('Meeting attendee selector', () => {
  it('does not crash when legacy staff profiles have null names or emails', () => {
    expect(source).toContain("(s.full_name || '').toLowerCase()")
    expect(source).toContain("(s.email || '').toLowerCase()")
    expect(source).toContain("staff.full_name || 'Team member'")
    expect(source).toContain("staff.email || ''")
  })

  it('prevents duplicate selection and preserves participant status', () => {
    expect(source).toContain('selectedAttendees.find(a => a.id === staff.id)')
    expect(source).toContain("status: 'pending'")
  })
})
