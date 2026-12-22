import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { canTransferOwnership, OWNERSHIP_TRANSFER_ROLES } from '../../../src/lib/permissions'

/**
 * The database is the boundary; this only stops the UI offering an action the
 * database will refuse. That makes drift between the two a real defect: a UI
 * that offers the action produces an error the user cannot interpret, and a UI
 * that hides it makes a permitted action unreachable.
 *
 * So the test reads the migration and asserts the same role set appears there,
 * rather than restating the constant.
 */
const MIGRATION = join(
  process.cwd(),
  'supabase/migrations/20261222190000_crm_tenant_ownership_integrity.sql'
)

describe('CRM ownership transfer authority', () => {
  it('permits the roles that may hand a record to another person', () => {
    for (const role of ['owner', 'admin', 'manager'] as const) {
      expect(canTransferOwnership(role), role).toBe(true)
    }
  })

  it('refuses roles without management authority', () => {
    for (const role of ['team_lead', 'staff'] as const) {
      expect(canTransferOwnership(role), role).toBe(false)
    }
    expect(canTransferOwnership(null)).toBe(false)
    expect(canTransferOwnership(undefined)).toBe(false)
  })

  it('matches the role list enforced by crm_assert_ownership_authority()', () => {
    const sql = readFileSync(MIGRATION, 'utf8')
    const guard = sql.slice(sql.indexOf('crm_assert_ownership_authority'))
    const match = guard.match(/v_role in \(([^)]*)\)/)
    expect(match, 'the migration no longer states a role list').not.toBeNull()
    const dbRoles = (match as RegExpMatchArray)[1]
      .split(',')
      .map((r) => r.trim().replace(/'/g, ''))
      .filter(Boolean)
      .sort()
    expect(dbRoles).toEqual([...OWNERSHIP_TRANSFER_ROLES].sort())
  })

  it('lets an ordinary member take or release a record without extra authority', () => {
    const sql = readFileSync(MIGRATION, 'utf8')
    // The guard returns early for a null target and for self-assignment, which
    // is what keeps "assign to me" and "unassign" available to every member.
    expect(sql).toMatch(/if v_target is null then\s*\n\s*return new;/)
    expect(sql).toMatch(/if v_target = v_actor then\s*\n\s*return new;/)
  })
})
