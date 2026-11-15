import { assertEquals } from 'https://deno.land/std@0.224.0/assert/mod.ts'
import { hasDirectStaffIdentity, resolveActiveStaffMembership } from './active-business.ts'

const a = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
const b = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
const c = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc'

const access = (business_id: string, access_role = 'owner', access_reason = 'direct_membership') => ({
  business_id, organization_id: 'org-1', access_role, access_reason,
})
const staff = (business_id: string, id = 'staff-1') => ({
  id, user_id: 'user-1', business_id, role: 'owner', active: true, is_active: true,
})

function clientWith(accessibleRows: any[], staffRows: any[] = [], accessError: unknown = null, staffError: unknown = null) {
  const filters: Array<[string, unknown]> = []
  const query: any = {
    select() { return this },
    eq(field: string, value: unknown) { filters.push([field, value]); return this },
    then(resolve: (value: unknown) => unknown, reject: (error: unknown) => unknown) {
      const data = staffRows.filter(row => filters.every(([field, value]) => row[field] === value))
      return Promise.resolve({ data, error: staffError }).then(resolve, reject)
    },
  }
  return {
    rpc: async () => ({ data: accessibleRows, error: accessError }),
    from: () => query,
  }
}

Deno.test('single accessible business remains the safe legacy default', async () => {
  const result = await resolveActiveStaffMembership(clientWith([access(a)], [staff(a)]), 'user-1', undefined)
  assertEquals('membership' in result ? result.membership.business_id : null, a)
  assertEquals('membership' in result ? result.membership.id : null, 'staff-1')
})

Deno.test('multiple accessible businesses require explicit selection', async () => {
  const result = await resolveActiveStaffMembership(clientWith([access(a), access(b)], [staff(a), staff(b, 'staff-2')]), 'user-1', undefined)
  assertEquals('error' in result ? result.status : null, 409)
})

Deno.test('explicit selection resolves the matching direct membership', async () => {
  const result = await resolveActiveStaffMembership(clientWith([access(a), access(b)], [staff(a), staff(b, 'staff-2')]), 'user-1', b)
  assertEquals('membership' in result ? result.membership.id : null, 'staff-2')
  assertEquals('membership' in result ? result.membership.business_id : null, b)
})

Deno.test('organization-scope access works without fabricating a staff row', async () => {
  const result = await resolveActiveStaffMembership(clientWith([access(b, 'group_admin')]), 'user-1', b)
  assertEquals('membership' in result ? result.membership.id : 'error', null)
  assertEquals('membership' in result ? result.membership.role : null, 'group_admin')
  assertEquals('membership' in result ? result.membership.hasDirectStaffMembership : true, false)
})

Deno.test('organization-scope metadata wins when both scopes cover one business', async () => {
  const rows = [access(a, 'staff', 'direct_membership'), access(a, 'group_admin', 'organization_scope')]
  const forward = await resolveActiveStaffMembership(clientWith(rows, [staff(a)]), 'user-1', a)
  const reverse = await resolveActiveStaffMembership(clientWith([...rows].reverse(), [staff(a)]), 'user-1', a)
  assertEquals('membership' in forward ? forward.membership.role : null, 'owner')
  assertEquals('membership' in forward ? forward.membership.access_reason : null, 'organization_scope')
  assertEquals('membership' in reverse ? reverse.membership.access_reason : null, 'organization_scope')
  assertEquals('membership' in forward ? forward.membership.membershipCount : null, 1)
})

Deno.test('a business outside the accessible set is denied', async () => {
  const result = await resolveActiveStaffMembership(clientWith([access(a)], [staff(a)]), 'user-1', c)
  assertEquals('error' in result ? result.status : null, 403)
})

Deno.test('nullable legacy active flags follow the database COALESCE(true) contract', async () => {
  const legacy = { ...staff(a), active: null, is_active: true }
  const legacyIsActive = { ...staff(b, 'staff-2'), active: true, is_active: null }
  const resultA = await resolveActiveStaffMembership(clientWith([access(a)], [legacy]), 'user-1', a)
  const resultB = await resolveActiveStaffMembership(clientWith([access(b)], [legacyIsActive]), 'user-1', b)
  assertEquals('membership' in resultA ? resultA.membership.id : null, 'staff-1')
  assertEquals('membership' in resultB ? resultB.membership.id : null, 'staff-2')
})

Deno.test('duplicate direct staff rows for one business fail closed', async () => {
  const result = await resolveActiveStaffMembership(clientWith([access(a)], [staff(a, 'staff-1'), staff(a, 'staff-2')]), 'user-1', a)
  assertEquals('error' in result ? result.status : null, 409)
})

Deno.test('accessible-business lookup errors fail closed', async () => {
  const result = await resolveActiveStaffMembership(clientWith([], [], new Error('rpc unavailable')), 'user-1', a)
  assertEquals('error' in result ? result.status : null, 500)
})

Deno.test('direct membership lookup errors fail closed', async () => {
  const result = await resolveActiveStaffMembership(clientWith([access(a)], [], null, new Error('db unavailable')), 'user-1', a)
  assertEquals('error' in result ? result.status : null, 500)
})

Deno.test('organization-scope membership is not a direct operational actor', async () => {
  const orgOnly = await resolveActiveStaffMembership(clientWith([access(b, 'group_admin', 'organization_scope')]), 'user-1', b)
  const direct = await resolveActiveStaffMembership(clientWith([access(a)], [staff(a)]), 'user-1', a)
  assertEquals('membership' in orgOnly ? hasDirectStaffIdentity(orgOnly.membership) : true, false)
  assertEquals('membership' in direct ? hasDirectStaffIdentity(direct.membership) : false, true)
})
