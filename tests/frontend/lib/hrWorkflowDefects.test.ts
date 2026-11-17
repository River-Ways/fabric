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
const atomicLeaveDecision = readFileSync(
  resolve(root, 'supabase/migrations/20261117200000_atomic_leave_decision.sql'),
  'utf8',
)

describe('HR leave requests supply the canonical required columns', () => {
  it('HumanResources LeaveTab submits through the atomic request-and-balance RPC', () => {
    const leaveTab = hr.slice(hr.indexOf('function LeaveTab('), hr.indexOf('// Attendance Tab'))
    expect(leaveTab).toContain("rpc('submit_leave_request'")
    expect(leaveTab).toContain('p_leave_type_id: form.leave_type')
    expect(leaveTab).toContain('p_total_days: days')
    expect(leaveTab).not.toContain("from('leave_requests').insert(")
  })

  it('HumanResources LeaveTab destructures businessId so it is in scope', () => {
    expect(hr).toMatch(/function LeaveTab\(\{\s*businessId,\s*staffId\s*\}/)
  })

  it('LeaveManagement submits through the atomic request-and-balance RPC', () => {
    expect(leaveMgmt).toContain("rpc('submit_leave_request'")
    expect(leaveMgmt).toContain('p_leave_type_id: form.leave_type_id')
    expect(leaveMgmt).toContain('p_total_days:')
    expect(leaveMgmt).not.toContain("from('leave_requests').insert(")
    expect(leaveMgmt).not.toContain("from('leave_balances').upsert(")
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


describe('Leave decisions commit request state and balance atomically', () => {
  it('routes approval and rejection through the single decision RPC', () => {
    expect(leaveMgmt).toContain("rpc('decide_leave_request'")
    expect(leaveMgmt).toContain("p_decision: 'approve'")
    expect(leaveMgmt).toContain('p_business_id: staff?.business_id')
    expect(leaveMgmt).toContain("p_decision: 'reject'")
    expect(leaveMgmt).not.toContain("rpc('update_leave_balance'")
  })

  it('locks and validates the pending request and requester balance in one transaction', () => {
    expect(atomicLeaveDecision).toContain('FOR UPDATE')
    expect(atomicLeaveDecision).toContain("v_request.status IS DISTINCT FROM 'pending'")
    expect(atomicLeaveDecision).toContain('v_request.business_id IS DISTINCT FROM v_actor.business_id')
    expect(atomicLeaveDecision).toContain('UPDATE public.leave_balances')
    expect(atomicLeaveDecision).toContain('UPDATE public.leave_requests')
    expect(atomicLeaveDecision).toContain('decide_leave_request(uuid, uuid, text, text)')
  })
})

const leaveDecisionFailClosed = readFileSync(
  resolve(root, 'supabase/migrations/20261117203000_leave_decision_fail_closed.sql'),
  'utf8',
)

describe('leave decision authorization fails closed for NULL values', () => {
  it('rejects a NULL role rather than allowing SQL UNKNOWN through the IF', () => {
    expect(leaveDecisionFailClosed).toContain("COALESCE(v_actor.role, '') NOT IN ('owner', 'admin', 'manager')")
  })

  it('rejects a NULL decision instead of falling through to the rejection branch', () => {
    expect(leaveDecisionFailClosed).toContain("p_decision IS NULL OR p_decision NOT IN ('approve', 'reject')")
  })

  it('treats NULL balance counters as zero before approving or decrementing', () => {
    expect(leaveDecisionFailClosed).toContain('COALESCE(v_balance.used_days, 0) + v_request.total_days')
    expect(leaveDecisionFailClosed).toContain('COALESCE(v_balance.total_days, 0)')
    expect(leaveDecisionFailClosed).toContain('GREATEST(COALESCE(pending_days, 0) - v_request.total_days, 0)')
  })

  it('preserves the atomic lock and tenant checks', () => {
    expect(leaveDecisionFailClosed).toContain('FOR UPDATE')
    expect(leaveDecisionFailClosed).toContain('v_request.business_id IS DISTINCT FROM v_actor.business_id')
    expect(leaveDecisionFailClosed).toContain('UPDATE public.leave_balances')
    expect(leaveDecisionFailClosed).toContain('UPDATE public.leave_requests')
  })
})


describe('leave request submission reserves balance atomically', () => {
  it('validates tenant, dates, leave type and available balance before inserting', () => {
    expect(atomicLeaveDecision).toContain('submit_leave_request')
    expect(atomicLeaveDecision).toContain('business_id = p_business_id')
    expect(atomicLeaveDecision).toContain('id = p_staff_id')
    expect(atomicLeaveDecision).toContain('v_leave_type.business_id')
    expect(atomicLeaveDecision).toContain('p_end_date < p_start_date')
    expect(atomicLeaveDecision).toContain('FOR UPDATE')
    expect(atomicLeaveDecision).toContain('pending_days')
    expect(atomicLeaveDecision).toContain("INSERT INTO public.leave_requests")
    expect(atomicLeaveDecision).toContain("UPDATE public.leave_balances")
  })

  it('uses the request start year for the balance on both submission and decision', () => {
    expect(atomicLeaveDecision).toContain('EXTRACT(YEAR FROM p_start_date)')
    expect(atomicLeaveDecision).toContain('EXTRACT(YEAR FROM v_request.start_date)')
    expect(leaveDecisionFailClosed).toContain('EXTRACT(YEAR FROM v_request.start_date)')
  })

  it('rejects NULL half-day flags and periods instead of accepting incomplete input', () => {
    expect(atomicLeaveDecision).toContain('OR p_half_day IS NULL')
    expect(atomicLeaveDecision).toContain('p_half_day_period IS NULL OR p_half_day_period NOT IN')
  })
})


describe('leave duration uses calendar dates rather than local DST offsets', () => {
  it('uses UTC date-only arithmetic in both leave request forms', () => {
    expect(leaveMgmt).toContain("Date.parse(form.end_date + 'T00:00:00Z')")
    expect(hr).toContain("Date.parse(form.end_date + 'T00:00:00Z')")
    expect(leaveMgmt).not.toContain('Math.ceil((new Date(form.end_date)')
  })
})


describe('leave approval visibility matches server authorization', () => {
  it('exposes the approval queue to managers as well as owners and admins', () => {
    expect(leaveMgmt).toContain("staff?.role === 'manager'")
    expect(leaveMgmt).toContain('{canApprove && (')
    expect(leaveMgmt).toContain("tab === 'approvals' && canApprove")
  })
})


describe('unlimited leave types preserve NULL balance caps', () => {
  it('does not convert NULL days_per_year into a zero-day allowance', () => {
    expect(atomicLeaveDecision).toContain('v_year, v_leave_type.days_per_year, 0, 0')
    expect(atomicLeaveDecision).toContain('v_balance.total_days IS NOT NULL')
    expect(leaveDecisionFailClosed).toContain('v_balance.total_days IS NOT NULL')
    expect(leaveDecisionFailClosed).not.toContain('> COALESCE(v_balance.total_days, 0)')
  })
})


describe('leave request overlap protection', () => {
  it('serializes requests per staff member and rejects overlapping active leave', () => {
    expect(atomicLeaveDecision).toContain('LIMIT 1\n   FOR UPDATE')
    expect(atomicLeaveDecision).toContain("lr.status IN ('pending', 'approved')")
    expect(atomicLeaveDecision).toContain("daterange(lr.start_date, lr.end_date, '[]')")
    expect(atomicLeaveDecision).toContain("USING ERRCODE = '23P01'")
  })

  it('allows distinct half-day periods on the same date without allowing full-day overlap', () => {
    expect(atomicLeaveDecision).toContain('lr.half_day_period IS DISTINCT FROM p_half_day_period')
    expect(atomicLeaveDecision).toContain('AND p_half_day')
  })
})


describe('leave balance UI preserves unlimited allowances and tenant scope', () => {
  it('represents NULL annual caps as unlimited instead of zero days', () => {
    expect(leaveMgmt).toContain('days_per_year: number | null')
    expect(leaveMgmt).toContain('totalDays === null ? null')
    expect(leaveMgmt).toContain("bal.available_days === null ? 'Unlimited'")
    expect(leaveMgmt).toContain("type.days_per_year === null ? 'Unlimited'")
  })

  it('filters personal leave requests by both business and staff', () => {
    const requestQuery = leaveMgmt.slice(leaveMgmt.indexOf(".from('leave_requests')"), leaveMgmt.indexOf(".from('leave_requests')") + 400)
    expect(requestQuery).toContain(".eq('business_id', staff.business_id)")
    expect(requestQuery).toContain(".eq('staff_id', staff.id)")
  })
})


describe('leave management workspace request lifecycle', () => {
  it('invalidates pending loads and clears prior workspace records on context changes', () => {
    expect(leaveMgmt).toContain('const loadGeneration = useRef(0)')
    expect(leaveMgmt).toContain('loadGeneration.current += 1')
    expect(leaveMgmt).toContain('setPendingApprovals([])')
    expect(leaveMgmt).toContain('const isCurrentWorkspace = () => generation === loadGeneration.current')
    expect(leaveMgmt).toContain('if (!isCurrentWorkspace()) return')
    expect(leaveMgmt).toContain('if (isCurrentWorkspace()) setLoading(false)')
  })
})
