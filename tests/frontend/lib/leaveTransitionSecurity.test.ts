import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const ROOT = process.cwd()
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
    expect(src).toContain('if (!reason.trim())')
    expect(src).toContain("This leave request could not be rejected.")
  })
})

describe('expense claim transitions are tenant- and state-scoped by database RPCs', () => {
  const src = read('src/pages/ExpenseClaims.tsx')

  it('rejects through the database transition and sends a non-empty reason', () => {
    const at = src.indexOf("supabase.rpc('reject_expense_claim'")
    expect(at).toBeGreaterThan(-1)
    const body = src.slice(at, at + 500)
    expect(body).toContain('p_claim_id: claimId')
    expect(body).toContain('p_rejected_by: staff.id')
    expect(body).toContain('p_rejection_reason: reason.trim()')
    expect(src).not.toContain('approver_comments:')
    expect(src).not.toMatch(/\\.from\\('expense_claims'\\)\\.update\\s*\\(\\s*\\{[^}]*\\brejection_reason\\s*:/s)
  })

  it('surfaces manager approval controls consistently with database authorization', () => {
    expect(src).toContain("const isAdmin = staff?.role === 'owner' || staff?.role === 'admin' || staff?.role === 'manager'")
    const leave = read('src/pages/LeaveManagement.tsx')
    expect(leave).toContain("const isAdmin = staff?.role === 'owner' || staff?.role === 'admin' || staff?.role === 'manager'")
  })

  it.each([
    ['handleApprove', 'approve_expense_claim', 'p_comments: null'],
    ['handleReject', 'reject_expense_claim', 'p_rejection_reason: reason.trim()'],
    ['handleMarkReimbursed', 'mark_expense_claim_reimbursed', 'p_reimbursed_by: staff.id'],
  ])('%s delegates tenant and state enforcement to %s', (handler, rpc, argument) => {
    const at = src.indexOf(`async function ${handler}`)
    expect(at).toBeGreaterThan(-1)
    const body = src.slice(at, at + 900)
    expect(body).toContain(`supabase.rpc('${rpc}'`)
    expect(body).toContain('p_claim_id: claimId')
    expect(body).toContain(argument)
    expect(body).toContain('if (error) throw error')
    expect(body).toContain('if (!data)')
    // The server-side RPC is the authorization boundary; no client-side
    // direct UPDATE is allowed to replace its tenant/state checks.
    expect(body).not.toContain(".from('expense_claims').update")
  })
})
