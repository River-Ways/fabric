import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'

describe('team membership operational workflow', () => {
  const organization = readFileSync('src/pages/Organization.tsx', 'utf8')
  const departments = readFileSync('src/pages/Departments.tsx', 'utf8')
  const teams = departments
  const archiveMigration = readFileSync('supabase/migrations/20261119230000_archive_org_structure_atomically.sql', 'utf8')
  const migration = readFileSync(
    'supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_team_membership_operationalization.sql',
    'utf8',
  )

  it('uses staff_assignments as the canonical membership model', () => {
    expect(organization).toContain(".from('staff_assignments')")
    expect(organization).toContain('staffByTeam')
    expect(organization).toContain('Manage members')
    expect(organization).not.toContain(".from('team_members')")
  })

  it('supports adding and removing active team assignments', () => {
    expect(organization).toContain("is_active: true")
    expect(organization).toContain("is_active: false")
    expect(organization).toContain('handleAddTeamMember')
    expect(organization).toContain('handleRemoveTeamMember')
    expect(organization).toContain('Active team assignments will be ended')
    expect(organization).not.toContain(".from('teams').delete")
    expect(departments).toContain(".from('teams').update({ is_active: false })")
    expect(departments).not.toContain(".from('teams').delete")
  })

  it('shows real membership counts in the Teams surface', () => {
    expect(departments).toContain(".from('staff_assignments')")
    expect(departments).toContain('member_count: counts.get(t.id) || 0')
  })

  it('scopes assignment reads to the current business and rejects cross-tenant links', () => {
    expect(migration).toContain('staff_assignments_business_read')
    expect(migration).toContain('Team and staff member must belong to the same business')
    expect(migration).toContain('Department and staff member must belong to the same business')
  })

  it('shows only active teams and limits team administration to owners and admins', () => {
    expect(teams).toContain(".eq('is_active', true)")
    expect(teams).toContain("staff?.role === 'owner' || staff?.role === 'admin'")
    expect(teams).toContain('if (!isAdmin || !formData.name || !staff?.business_id)')
    expect(teams).toContain('if (!isAdmin) return')
    expect(teams).toContain('{isAdmin && <button')
    expect(teams).toContain('aria-label={`Archive ${team.name}`}')
  })

  it('archives teams and departments in one tenant-checked database transaction', () => {
    expect(organization).toContain("supabase.rpc('archive_org_structure'")
    expect(teams).toContain("supabase.rpc('archive_org_structure'")
    expect(archiveMigration).toContain("COALESCE(v_staff.role, '') NOT IN ('owner', 'admin')")
    expect(archiveMigration).toContain('FOR UPDATE')
    expect(archiveMigration).toContain('UPDATE public.staff_assignments')
    expect(archiveMigration).toContain('UPDATE public.teams')
    expect(archiveMigration).toContain('UPDATE public.departments')
    expect(archiveMigration).toContain("ERRCODE = '42501'")
  })
})
