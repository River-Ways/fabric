import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

// Regression: two HR workflows could not be completed by a real customer.
//
// 1. leave_requests.business_id is NOT NULL (002_frontend_compat.sql) and
//    total_days is NOT NULL (039_operations_backbone.sql). HumanResources.tsx
//    supplied neither, so every leave request from that surface failed with
//    'null value in column "business_id"'. LeaveManagement.tsx had the same
//    missing business_id.
//
// 2. attendance_records could not be written when the business had no
//    attendance_policies row. sync_legacy_attendance_writer used
//    `select coalesce(ap.timezone,'Africa/Lagos') into v_timezone ... limit 1`,
//    and SELECT ... INTO assigns NULL on no match, so `v_now at time zone NULL`
//    made `date` NULL -> 'null value in column "date"'. The fix re-asserts the
//    default and guarantees date; the client now also sends business_id.
//
// These assertions fail against the pre-fix code and pass after it.
const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..')
const hr = readFileSync(resolve(root, 'src/pages/HumanResources.tsx'), 'utf8')
const leaveMgmt = readFileSync(resolve(root, 'src/pages/LeaveManagement.tsx'), 'utf8')
const bridge = readFileSync(
  resolve(root, 'supabase/migrations/20260925143900_bridge_legacy_attendance_writer.sql'),
  'utf8',
)
const closure = readFileSync(
  resolve(root, 'supabase/migrations/20261110120000_hr_workflow_defect_closure.sql'),
  'utf8',
)

describe('HR leave requests supply the canonical required columns', () => {
  it('HumanResources LeaveTab passes business_id and total_days', () => {
    const insert = hr.slice(hr.indexOf("from('leave_requests').insert("))
    const body = insert.slice(0, insert.indexOf('})'))
    expect(body).toContain('business_id: businessId')
    expect(body).toContain('total_days: days')
  })

  it('HumanResources LeaveTab destructures businessId so it is in scope', () => {
    expect(hr).toMatch(/function LeaveTab\(\{\s*businessId,\s*staffId\s*\}/)
  })

  it('LeaveManagement supplies business_id as well', () => {
    const insert = leaveMgmt.slice(leaveMgmt.indexOf("from('leave_requests').insert("))
    const body = insert.slice(0, insert.indexOf('})'))
    expect(body).toContain('business_id: staff.business_id')
    expect(body).toContain('total_days:')
  })
})

describe('HR attendance check-in supplies business_id', () => {
  it('AttendanceTab passes business_id on insert', () => {
    const insert = hr.slice(hr.indexOf("from('attendance_records').insert("))
    const body = insert.slice(0, insert.indexOf('})'))
    expect(body).toContain('business_id: businessId')
  })

  it('AttendanceTab destructures businessId so it is in scope', () => {
    expect(hr).toMatch(/function AttendanceTab\(\{\s*businessId,\s*staffId\s*\}/)
  })
})

describe('the attendance bridge cannot null out the NOT NULL date', () => {
  it('the original migration is the defect being closed', () => {
    // Documents why the closure exists: the coalesce was inside the query, so
    // an empty attendance_policies table still produced a NULL timezone.
    expect(bridge).toContain("select coalesce(ap.timezone, 'Africa/Lagos') into v_timezone")
  })

  it('the closure re-asserts the timezone default outside the query', () => {
    expect(closure).toContain('v_timezone := coalesce(v_timezone, ')
  })

  it('the closure guarantees date is populated', () => {
    expect(closure).toContain('if new.date is null then')
  })
})

describe('tenant consistency is enforced server-side', () => {
  it('the leave bridge derives business_id from the referenced staff row', () => {
    expect(closure).toContain('bridge_leave_request_tenant')
    expect(closure).toMatch(/select s\.business_id into v_business_id from public\.staff/)
  })

  it('the leave bridge rejects a business_id that disagrees with the staff row', () => {
    expect(closure).toContain('must reference staff in the same business')
  })

  it('the leave bridge maps the legacy days_requested onto total_days', () => {
    expect(closure).toContain('new.total_days := new.days_requested')
  })
})


describe('HumanResources leave requests use real tenant-owned leave types', () => {
  it('loads leave type UUIDs from the active business instead of hard-coded labels', () => {
    const leaveTab = hr.slice(hr.indexOf('function LeaveTab('), hr.indexOf('// Attendance Tab'))
    expect(leaveTab).toContain("from('leave_types')")
    expect(leaveTab).toContain(".eq('business_id', businessId)")
    expect(leaveTab).toContain('leave_type_id: form.leave_type')
    expect(leaveTab).not.toContain("id: 'annual'")
  })

  it('rejects a leave type owned by a different business on insert and update', () => {
    expect(closure).toContain('lt.business_id = v_business_id')
    expect(closure).toContain('leave_type_id, total_days, days_requested on public.leave_requests')
    expect(closure).toContain('must use a leave type from the same business')
  })
})


describe('Leave Management approvals update the requester exactly once', () => {
  it('resolves team approvals from the pending approvals collection', () => {
    expect(leaveMgmt).toContain('pendingApprovals.find(item => item.id === requestId)?.request')
    expect(leaveMgmt).not.toContain('const req = requests.find(r => r.id === requestId)')
  })

  it('updates the requester balance, not the approver balance', () => {
    expect(leaveMgmt).toContain('p_staff_id: req.staff_id')
    expect(leaveMgmt).not.toContain('p_staff_id: staff?.id')
  })

  it('uses a conditional pending transition before changing balances', () => {
    expect(leaveMgmt).toContain(".eq('status', 'pending').select('id').maybeSingle()")
    expect(leaveMgmt).toContain('if (updateError || !approvedRow)')
  })
})


describe('Leave Management rejection reconciles the requester's pending balance', () => {
  it('uses the pending approval record and a conditional pending transition', () => {
    expect(leaveMgmt).toContain("status: 'rejected'")
    expect(leaveMgmt).toContain(".eq('status', 'pending').select('id').maybeSingle()")
    expect(leaveMgmt).toContain('if (updateError || !rejectedRow)')
  })

  it('releases pending days against the requester leave balance', () => {
    expect(leaveMgmt).toContain("p_staff_id: req.staff_id")
    expect(leaveMgmt).toContain("p_type: 'reject'")
  })
})


describe('Leave decisions commit request state and balance atomically', () => {
  it('routes approval and rejection through the single decision RPC', () => {
    expect(leaveMgmt).toContain("rpc('decide_leave_request'")
    expect(leaveMgmt).toContain("p_decision: 'approve'")
    expect(leaveMgmt).toContain("p_decision: 'reject'")
    expect(leaveMgmt).not.toContain("rpc('update_leave_balance'")
  })

  it('locks and validates the pending request and requester balance in one transaction', () => {
    expect(closure).toContain('FOR UPDATE')
    expect(closure).toContain("v_request.status IS DISTINCT FROM 'pending'")
    expect(closure).toContain('v_request.business_id IS DISTINCT FROM v_actor.business_id')
    expect(closure).toContain('UPDATE public.leave_balances')
    expect(closure).toContain('UPDATE public.leave_requests')
    expect(closure).toContain('decide_leave_request(uuid, text, text)')
  })
})
