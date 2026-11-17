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

describe('HR views follow the selected business and membership', () => {

  it('blocks self-service writes until active business membership resolves', () => {
    expect(hr).toContain("if (!businessId || !staffId)")
    expect(hr).toContain(".eq('id', todayRecord.id).eq('business_id', businessId)")
  })

  it('passes the active-business employee ID to every self-service tab', () => {
    expect(hr).not.toContain('staffId={staff?.id}')
    expect(hr.match(/staffId={activeStaffId}/g)?.length).toBe(4)
  })

  it('resolves the current employee row in the active business', () => {
    expect(hr).toContain('activeBusinessId, loading: businessLoading')
    expect(hr).toContain("setWorkspaceStaff({ businessId, staffId: data.id })")
    expect(hr).toContain('workspaceStaff?.businessId === businessId')
  })

  it('reloads staff-scoped views when the selected business or membership changes', () => {
    expect(hr).toContain('}, [businessId, staffId])')
    expect(hr).toContain("eq('staff_id', staffId)")
  })

  it('scopes HR records to the active business and reloads on switch', () => {
    expect(hr).toContain(".from('performance_reviews').select('*').eq('business_id', businessId)")
    expect(hr).toContain(".from('staff_contracts').select('*').eq('business_id', businessId)")
    expect(hr).toContain(".from('training_records').select('*').eq('business_id', businessId)")
    expect(hr).toContain("insert({ ...form, business_id: businessId })")
  })
})


describe('HR leave types use the selected business schema', () => {
  it('loads real UUID leave types from the selected business instead of placeholder strings', () => {
    expect(hr).toContain(".from('leave_types').select('id,name,days_per_year')")
    expect(hr).toContain(".eq('business_id', businessId).eq('is_active', true)")
    expect(hr).toContain('leave_type_id: form.leave_type')
    expect(hr).not.toContain("{ id: 'annual', label: 'Annual Leave'")
  })

  it('keeps leave request reads inside the active business and displays canonical total_days', () => {
    const leaveTab = hr.slice(hr.indexOf('// Leave Tab'), hr.indexOf('// Attendance Tab'))
    expect(leaveTab).toContain(".eq('business_id', businessId)")
    expect(leaveTab).toContain('{req.total_days ?? req.days_requested')
  })

  it('ignores stale leave-request responses after a workspace switch or newer refresh', () => {
    const leaveTab = hr.slice(hr.indexOf('// Leave Tab'), hr.indexOf('// Attendance Tab'))
    expect(leaveTab).toContain('const requestsGeneration = useRef(0)')
    expect(leaveTab).toContain('const generation = ++requestsGeneration.current')
    expect(leaveTab).toContain('if (generation !== requestsGeneration.current) return')
  })
})
