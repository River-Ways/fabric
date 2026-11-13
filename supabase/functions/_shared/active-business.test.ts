import { assertEquals } from 'https://deno.land/std@0.224.0/assert/mod.ts'
import { resolveActiveStaffMembership } from './active-business.ts'

const a = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
const b = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
const c = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc'

function clientWith(rows: any[], error: unknown = null) {
  const filters: Array<[string, unknown]> = []
  const query: any = {
    select() { return this },
    eq(field: string, value: unknown) { filters.push([field, value]); return this },
    then(resolve: (value: unknown) => unknown, reject: (error: unknown) => unknown) {
      const data = rows.filter(row => filters.every(([field, value]) => row[field] === value))
      return Promise.resolve({ data, error }).then(resolve, reject)
    },
  }
  return { from: () => query }
}

const membership = (business_id: string, id = 'staff-1') => ({
  id, business_id, role: 'owner', active: true, is_active: true,
})

Deno.test('single active membership remains the safe legacy default', async () => {
  const result = await resolveActiveStaffMembership(clientWith([membership(a)]), 'user-1', undefined)
  assertEquals('membership' in result ? result.membership.business_id : null, a)
})

Deno.test('multiple memberships require an explicit selected business', async () => {
  const result = await resolveActiveStaffMembership(clientWith([membership(a), membership(b, 'staff-2')]), 'user-1', undefined)
  assertEquals('error' in result ? result.status : null, 409)
})

Deno.test('explicit selection resolves the matching active membership', async () => {
  const result = await resolveActiveStaffMembership(clientWith([membership(a), membership(b, 'staff-2')]), 'user-1', b)
  assertEquals('membership' in result ? result.membership.id : null, 'staff-2')
  assertEquals('membership' in result ? result.membership.business_id : null, b)
})

Deno.test('a business outside the active membership set is denied', async () => {
  const result = await resolveActiveStaffMembership(clientWith([membership(a)]), 'user-1', c)
  assertEquals('error' in result ? result.status : null, 403)
})

Deno.test('duplicate active staff rows for one business fail closed', async () => {
  const result = await resolveActiveStaffMembership(clientWith([membership(a, 'staff-1'), membership(a, 'staff-2')]), 'user-1', a)
  assertEquals('error' in result ? result.status : null, 409)
})

Deno.test('membership lookup errors fail closed', async () => {
  const result = await resolveActiveStaffMembership(clientWith([], new Error('db unavailable')), 'user-1', a)
  assertEquals('error' in result ? result.status : null, 500)
})
