import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const ROOT = join(__dirname, '..', '..', '..')
const read = (path: string) => readFileSync(join(ROOT, path), 'utf8')

describe('leave transitions use atomic, server-authorized RPCs', () => {
  const src = read('src/pages/LeaveManagement.tsx')

  it('submits the request and reserves its annual balance in one RPC', () => {
    const at = src.indexOf("supabase.rpc('submit_leave_request'")
    expect(at).toBeGreaterThan(-1)
    const body = src.slice(at, at + 700)
    expect(body).toContain('p_business_id: staff.business_id')
    expect(body).toContain('p_leave_type_id: form.leave_type_id')
    expect(body).toContain('p_total_days:')
    expect(src).not.toContain("from('leave_requests').insert")
    expect(src).not.toContain("from('leave_balances').upsert")
  })

  it('approves through the atomic database transition and verifies the returned row', () => {
    const at = src.indexOf("supabase.rpc('approve_leave_request'")
    expect(at).toBeGreaterThan(-1)
    const body = src.slice(at, at + 500)
    expect(body).toContain('p_request_id: requestId')
    expect(body).toContain('p_approved_by: staff.id')
    expect(src).not.toContain("rpc('update_leave_balance'")
    expect(src).toContain("This leave request could not be approved.")
  })

  it('rejects through the atomic database transition and requires a reason', () => {
    const at = src.indexOf("supabase.rpc('reject_leave_request'")
    expect(at).toBeGreaterThan(-1)
    const body = src.slice(at, at + 500)
    expect(body).toContain('p_request_id: requestId')
    expect(body).toContain('p_rejected_by: staff.id')
    expect(body).toContain('p_rejection_reason: reason.trim()')
    expect(src).toMatch(/if (!reason\.trim\(\)\)/)
    expect(src).toContain("This leave request could not be rejected.")
  })
})

describe('expense claim transitions are tenant- and state-scoped', () => {
  const src = read('src/pages/ExpenseClaims.tsx')

  it('writes expense rejection notes to the migrated approval comments column', () => {
    expect(src).toContain('approver_comments: reason.trim()')
    expect(src).not.toContain('rejection_reason:')
  })

  it('surfaces manager approval controls consistently with database authorization', () => {
    expect(src).toContain("const isAdmin = staff?.role === 'owner' || staff?.role === 'admin' || staff?.role === 'manager'")
    const leave = read('src/pages/LeaveManagement.tsx')
    expect(leave).toContain("const isAdmin = staff?.role === 'owner' || staff?.role === 'admin' || staff?.role === 'manager'")
  })

  it.each([
    ['handleApprove', 'pending'],
    ['handleReject', 'pending'],
    ['handleMarkReimbursed', 'approved'],
  ])('%s only changes a claim in the active business from %s', (handler, expectedStatus) => {
    const at = src.indexOf(`async function ${handler}`)
    expect(at).toBeGreaterThan(-1)
    const body = src.slice(at, at + 1200)
    expect(body).toContain('staff?.business_id')
    expect(body).toContain(".eq('business_id', staff.business_id)")
    expect(body).toContain(`.eq('status', '${expectedStatus}')`)
    expect(body).toContain('.select(\'id\').maybeSingle()')
  })
})
