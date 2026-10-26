import { describe, expect, it } from 'vitest'
import { STAFF_DIRECTORY_COLUMNS } from '../../../src/lib/staffColumns'

const columns = STAFF_DIRECTORY_COLUMNS.split(',').map(column => column.trim())

describe('staff directory select contract', () => {
  it('includes the core fields needed to render a staff member', () => {
    expect(columns).toEqual(expect.arrayContaining(['id', 'business_id', 'name', 'email']))
  })

  it('does not select functional_role_id from staff', () => {
    // Functional roles are stored in staff_functional_roles, not staff.
    // A missing column makes PostgREST reject the entire directory query.
    expect(columns).not.toContain('functional_role_id')
  })

  it('does not use a wildcard that can break column-level privacy grants', () => {
    expect(columns).not.toContain('*')
  })

  it('does not request HR-sensitive columns from the shared directory projection', () => {
    expect(columns).not.toContain('date_of_birth')
    expect(columns).not.toContain('emergency_contact')
  })
})
