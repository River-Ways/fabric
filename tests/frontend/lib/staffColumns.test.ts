import { describe, expect, it } from 'vitest'
import { STAFF_DIRECTORY_COLUMNS } from '../../../src/lib/staffColumns'

describe('staff directory select contract', () => {
  it('selects only columns expected on the live staff directory schema', () => {
    const columns = STAFF_DIRECTORY_COLUMNS.split(',').map(column => column.trim())

    expect(columns).toContain('id')
    expect(columns).toContain('business_id')
    expect(columns).toContain('name')
    expect(columns).toContain('email')
    // Functional roles are stored in staff_functional_roles, not staff.
    // A missing column here makes PostgREST reject the entire staff query.
    expect(columns).not.toContain('functional_role_id')
  })
})
