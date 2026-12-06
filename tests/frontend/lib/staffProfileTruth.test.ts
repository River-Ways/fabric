import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

describe('staff profile truthfulness contract', () => {
  const source = readFileSync('src/pages/StaffProfile.tsx', 'utf8')

  it('does not invent employment history or performance claims', () => {
    expect(source).not.toMatch(/Closed ₦(?:18|12)M|Top performer|Rookie of the year|Promoted to .*Jan 2024/)
    expect(source).not.toMatch(/112%|Deals closed|Of quota/)
    expect(source).not.toMatch(/CRM workspace|Sales representative/)
  })

  it('does not present hardcoded module access as a member permission result', () => {
    expect(source).not.toContain('WorkspaceAccess')
    expect(source).not.toContain('workspaceAccess')
    expect(source).toContain('Employment details')
  })

  it('uses the actual staff record and labels missing profile fields honestly', () => {
    expect(source).toContain('profile.job_title || profile.role || \'Not set\'')
    expect(source).toContain('profile.department || \'Not set\'')
    expect(source).toContain('formatDate(new Date(profile.created_at))')
  })
})
