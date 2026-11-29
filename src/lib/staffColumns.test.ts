import { describe, expect, it } from 'vitest'
import { STAFF_DIRECTORY_COLUMNS } from './staffColumns'

/**
 * Regression guard for the pre-ads convergence work.
 *
 * `functional_role_id` is not a column on `staff` in production. It was added
 * only by `027_functional_roles.sql`, on installs that replayed that migration,
 * and production never received it. Because every staff read goes through
 * STAFF_DIRECTORY_COLUMNS, listing it there made the auth bootstrap, the People
 * directory and the staff profile all fail with
 * `column "functional_role_id" does not exist`.
 *
 * Functional roles are many-to-many: they live in `staff_functional_roles`,
 * which is unique on (staff_id, functional_role_id), and are read through
 * useToolAccess. A scalar column on `staff` could not represent multiple roles.
 */
describe('STAFF_DIRECTORY_COLUMNS', () => {
  const columns = STAFF_DIRECTORY_COLUMNS.split(',').map(c => c.trim())

  it('does not name functional_role_id, which is not a staff column', () => {
    expect(columns).not.toContain('functional_role_id')
  })

  it('does not name the columns authenticated holds no SELECT on', () => {
    // Selecting either of these fails outright, so a `select('*')` or an
    // accidental re-add is a hard failure rather than a silent data leak.
    expect(columns).not.toContain('date_of_birth')
    expect(columns).not.toContain('emergency_contact')
  })

  it('is a comma-separated list of bare column names', () => {
    for (const c of columns) {
      expect(c).toMatch(/^[a-z_][a-z_0-9]*$/)
    }
  })

  it('has no duplicates', () => {
    expect(new Set(columns).size).toBe(columns.length)
  })

  it('keeps the identity and membership fields the bootstrap depends on', () => {
    // AuthContext resolves membership before the detail read and falls back to
    // session identity, so these must stay present or the fallback loses shape.
    for (const required of ['id', 'user_id', 'business_id', 'role', 'full_name']) {
      expect(columns).toContain(required)
    }
  })
})
