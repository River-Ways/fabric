import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const organization = readFileSync(resolve(process.cwd(), 'src/pages/Organization.tsx'), 'utf8')

describe('Organization team management tenant scope', () => {
  it('pins team updates to both the selected team id and selected business', () => {
    expect(organization).toContain("supabase.from('teams').update(data).eq('id', editingItem.id).eq('business_id', businessId)")
  })

  it('uses the atomic membership RPC instead of direct staff_assignments writes', () => {
    expect(organization).toContain("supabase.rpc('replace_team_members'")
    expect(organization).not.toMatch(/from\('staff_assignments'\)\s*\.insert/)
    expect(organization).not.toMatch(/from\('staff_assignments'\)\s*\.update/)
  })

  it('pins team deletion to the selected business', () => {
    expect(organization).toContain(".update({ is_active: false }).eq('id', id).eq('business_id', businessId)")
  })

  it('deduplicates department roster people by canonical staff identity', () => {
    expect(organization).toContain('new Map((staffByDept[d.id] || []).filter(Boolean).map(person => [person.id, person]))')
  })

  it('keeps legacy nullable active departments, teams, and assignments visible', () => {
    expect(organization).toContain(".or('is_active.is.null,is_active.eq.true')")
    expect(organization).not.toContain(".eq('is_active', true)")
  })
})
