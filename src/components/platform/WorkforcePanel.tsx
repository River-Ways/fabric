import { useCallback, useEffect, useMemo, useState } from 'react'
import {
  AlertTriangle,
  Check,
  ChevronRight,
  Clock,
  Mail,
  Plus,
  RefreshCw,
  ShieldCheck,
  UserMinus,
  UserPlus,
  Users,
  X,
} from 'lucide-react'
import { useToast } from '../Toast'
import { formatDate, formatDateTime } from '../../lib/format'
import {
  activatePlatformEmployee,
  createPlatformAssignment,
  fetchPlatformEmployeeDetail,
  fetchPlatformWorkforceDirectory,
  grantPlatformScope,
  offboardPlatformEmployee,
  registerPlatformEmployee,
  reinstatePlatformEmployee,
  revokePlatformScope,
  setPlatformEmployeeProfile,
  suspendPlatformEmployee,
  updatePlatformAssignment,
  upsertPlatformDepartment,
  type PlatformDirectoryEmployee,
  type PlatformEmployeeDetail,
  type PlatformWorkforceDirectory,
} from '../../lib/platformWorkforce'

// ============================================================================
// Workforce Panel — Stage 2, Domain 16
//
// The owner's instrument for delegation. It is a view over server decisions:
// nothing here grants authority by being rendered. Every mutation calls an RPC
// that re-checks workforce.manage (or workforce.grants.write) at execution and
// writes an audit row.
// ============================================================================

const STATUS_TONE: Record<string, string> = {
  active: 'border-emerald-400/30 bg-emerald-400/10 text-emerald-300',
  invited: 'border-sky-400/30 bg-sky-400/10 text-sky-300',
  suspended: 'border-amber-400/30 bg-amber-400/10 text-amber-300',
  offboarded: 'border-white/15 bg-white/5 text-slate-400',
}

const ASSIGNMENT_TONE: Record<string, string> = {
  assigned: 'border-sky-400/30 bg-sky-400/10 text-sky-300',
  in_progress: 'border-indigo-400/30 bg-indigo-400/10 text-indigo-300',
  blocked: 'border-amber-400/30 bg-amber-400/10 text-amber-300',
  submitted: 'border-indigo-400/30 bg-indigo-400/10 text-indigo-300',
  approved: 'border-emerald-400/30 bg-emerald-400/10 text-emerald-300',
  rejected: 'border-rose-400/30 bg-rose-400/10 text-rose-300',
  cancelled: 'border-white/15 bg-white/5 text-slate-400',
  closed: 'border-white/15 bg-white/5 text-slate-400',
}

function Chip({ children, tone }: { children: React.ReactNode; tone?: string }) {
  return (
    <span className={`inline-flex items-center gap-1 rounded-full border px-2 py-0.5 text-[11px] font-medium ${tone ?? 'border-white/15 bg-white/5 text-slate-300'}`}>
      {children}
    </span>
  )
}

function Panel({ title, subtitle, children, action }: {
  title: string
  subtitle?: string
  children: React.ReactNode
  action?: React.ReactNode
}) {
  return (
    <section className="rounded-2xl border border-white/10 bg-white/[0.03] p-5">
      <div className="mb-4 flex flex-wrap items-start justify-between gap-3">
        <div>
          <h2 className="text-base font-medium text-white">{title}</h2>
          {subtitle && <p className="mt-1 max-w-2xl text-xs leading-5 text-slate-400">{subtitle}</p>}
        </div>
        {action}
      </div>
      {children}
    </section>
  )
}

export default function WorkforcePanel() {
  const { success, error: toastError } = useToast()
  const [data, setData] = useState<PlatformWorkforceDirectory | null>(null)
  const [denied, setDenied] = useState(false)
  const [loading, setLoading] = useState(true)
  const [busy, setBusy] = useState('')
  const [detail, setDetail] = useState<PlatformEmployeeDetail | null>(null)

  const [showRegister, setShowRegister] = useState(false)
  const [regEmail, setRegEmail] = useState('')
  const [regName, setRegName] = useState('')
  const [regDept, setRegDept] = useState('')
  const [regPosition, setRegPosition] = useState('')

  const [grantFor, setGrantFor] = useState<PlatformDirectoryEmployee | null>(null)
  const [grantScope, setGrantScope] = useState('')
  const [grantReason, setGrantReason] = useState('')
  const [grantDays, setGrantDays] = useState('')

  const [assignOpen, setAssignOpen] = useState(false)
  const [assignTitle, setAssignTitle] = useState('')
  const [assignAssignee, setAssignAssignee] = useState('')
  const [assignDept, setAssignDept] = useState('')
  const [assignScope, setAssignScope] = useState('')
  const [assignDue, setAssignDue] = useState('')
  const [assignCriteria, setAssignCriteria] = useState('')
  const [assignApproval, setAssignApproval] = useState(true)

  const [deptKey, setDeptKey] = useState('')
  const [deptName, setDeptName] = useState('')
  const [deptHead, setDeptHead] = useState('')

  const load = useCallback(async () => {
    setLoading(true)
    try {
      const next = await fetchPlatformWorkforceDirectory()
      setData(next)
      setDenied(next === null)
    } catch (e) {
      toastError(e instanceof Error ? e.message : 'Unable to load the workforce directory')
      setDenied(true)
    } finally {
      setLoading(false)
    }
  }, [toastError])

  useEffect(() => { void load() }, [load])

  const activeEmployees = useMemo(
    () => (data?.employees ?? []).filter(e => e.employment_status === 'active'),
    [data],
  )
  const counts = useMemo(() => ({
    total: data?.employees.length ?? 0,
    active: activeEmployees.length,
    suspended: (data?.employees ?? []).filter(e => e.employment_status === 'suspended').length,
    unlinked: (data?.employees ?? []).filter(e => !e.has_identity && e.employment_status !== 'offboarded').length,
    expiring: data?.expiring_within_30d.length ?? 0,
    awaiting: data?.awaiting_approval.length ?? 0,
  }), [data, activeEmployees])

  const withBusy = async (key: string, fn: () => Promise<void>, done: string) => {
    setBusy(key)
    try {
      await fn()
      success(done)
      await load()
    } catch (e) {
      toastError(e instanceof Error ? e.message : 'The operation was refused')
    } finally {
      setBusy('')
    }
  }

  const openDetail = async (employeeId: string) => {
    try {
      setDetail(await fetchPlatformEmployeeDetail(employeeId))
    } catch (e) {
      toastError(e instanceof Error ? e.message : 'Unable to read that record')
    }
  }

  if (loading && !data) {
    return <div className="rounded-2xl border border-white/10 bg-white/[0.03] p-8 text-sm text-slate-400">Loading workforce…</div>
  }

  if (denied || !data) {
    return (
      <div className="rounded-2xl border border-white/10 bg-white/[0.03] p-8">
        <ShieldCheck className="text-amber-400" size={28} />
        <h2 className="mt-3 text-lg font-medium text-white">Workforce management is not available to you</h2>
        <p className="mt-2 max-w-xl text-sm leading-6 text-slate-400">
          This panel requires the <code className="rounded bg-white/10 px-1">workforce.manage</code> scope.
          Holding a River Ways position is not authority; only a grant is.
        </p>
        <button onClick={() => void load()} className="mt-4 inline-flex items-center gap-2 rounded-lg border border-white/15 px-3 py-2 text-sm text-slate-200 hover:bg-white/5">
          <RefreshCw size={15} /> Re-check
        </button>
      </div>
    )
  }

  return (
    <div className="space-y-6">
      <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
        {[
          { label: 'Employees', value: counts.total, hint: `${counts.active} active` },
          { label: 'Suspended', value: counts.suspended, hint: 'authority removed, grant rows kept' },
          { label: 'Grants expiring', value: counts.expiring, hint: 'next 30 days' },
          { label: 'Awaiting approval', value: counts.awaiting, hint: 'submitted work' },
        ].map(s => (
          <div key={s.label} className="rounded-2xl border border-white/10 bg-white/[0.03] p-4">
            <p className="text-xs uppercase tracking-wide text-slate-400">{s.label}</p>
            <p className="mt-1 text-2xl font-semibold text-white">{s.value}</p>
            <p className="mt-1 text-[11px] text-slate-500">{s.hint}</p>
          </div>
        ))}
      </div>

      {counts.unlinked > 0 && (
        <div className="flex items-start gap-3 rounded-2xl border border-amber-400/20 bg-amber-400/10 p-4 text-sm text-amber-200">
          <AlertTriangle size={18} className="mt-0.5 shrink-0" />
          <p>
            {counts.unlinked} employee{counts.unlinked === 1 ? '' : 's'} have a work email with no sign-in account yet.
            A grant to them is real authority that nobody can currently use. They hold it the moment they sign in
            with that address.
          </p>
        </div>
      )}

      <Panel
        title="People"
        subtitle="Employment is not authority. Scope chips show the grants that are live right now — expired and revoked grants stay visible in each person's history."
        action={
          <button
            onClick={() => setShowRegister(v => !v)}
            className="inline-flex items-center gap-2 rounded-lg bg-white px-3 py-2 text-sm font-medium text-slate-950"
          >
            <UserPlus size={15} /> Register employee
          </button>
        }
      >
        {showRegister && (
          <form
            className="mb-5 grid gap-3 rounded-xl border border-white/10 bg-white/[0.02] p-4 sm:grid-cols-2"
            onSubmit={(ev) => {
              ev.preventDefault()
              void withBusy('register', async () => {
                await registerPlatformEmployee({
                  workEmail: regEmail.trim(),
                  fullName: regName.trim() || undefined,
                  departmentKey: regDept || null,
                  position: regPosition.trim() || null,
                })
                setRegEmail(''); setRegName(''); setRegDept(''); setRegPosition(''); setShowRegister(false)
              }, 'Employee registered. They hold no authority until a scope is granted.')
            }}
          >
            <label className="text-xs text-slate-300">
              Work email
              <input required type="email" value={regEmail} onChange={e => setRegEmail(e.target.value)}
                placeholder="name@riverways.com"
                className="mt-1 w-full rounded-lg border border-white/15 bg-slate-950 px-3 py-2 text-sm text-white" />
            </label>
            <label className="text-xs text-slate-300">
              Full name
              <input value={regName} onChange={e => setRegName(e.target.value)}
                className="mt-1 w-full rounded-lg border border-white/15 bg-slate-950 px-3 py-2 text-sm text-white" />
            </label>
            <label className="text-xs text-slate-300">
              Department
              <select value={regDept} onChange={e => setRegDept(e.target.value)}
                className="mt-1 w-full rounded-lg border border-white/15 bg-slate-950 px-3 py-2 text-sm text-white">
                <option value="">—</option>
                {data.departments.filter(d => d.is_active).map(d => (
                  <option key={d.key} value={d.key}>{d.name}</option>
                ))}
              </select>
            </label>
            <label className="text-xs text-slate-300">
              Position
              <input value={regPosition} onChange={e => setRegPosition(e.target.value)}
                className="mt-1 w-full rounded-lg border border-white/15 bg-slate-950 px-3 py-2 text-sm text-white" />
            </label>
            <div className="sm:col-span-2 flex justify-end gap-2">
              <button type="button" onClick={() => setShowRegister(false)}
                className="rounded-lg border border-white/15 px-3 py-2 text-sm text-slate-300">Cancel</button>
              <button type="submit" disabled={busy === 'register'}
                className="rounded-lg bg-white px-3 py-2 text-sm font-medium text-slate-950 disabled:opacity-50">
                {busy === 'register' ? 'Registering…' : 'Register'}
              </button>
            </div>
          </form>
        )}

        <div className="overflow-x-auto">
          <table className="w-full min-w-[900px] text-left text-sm">
            <thead className="text-[11px] uppercase tracking-wide text-slate-500">
              <tr>
                <th className="pb-2 pr-4 font-medium">Employee</th>
                <th className="pb-2 pr-4 font-medium">Department</th>
                <th className="pb-2 pr-4 font-medium">Status</th>
                <th className="pb-2 pr-4 font-medium">Live scopes</th>
                <th className="pb-2 pr-4 font-medium">Work</th>
                <th className="pb-2 font-medium">Actions</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-white/5">
              {data.employees.map(e => (
                <tr key={e.id} className="align-top">
                  <td className="py-3 pr-4">
                    <button onClick={() => void openDetail(e.id)} className="group text-left">
                      <span className="flex items-center gap-2 font-medium text-white group-hover:underline">
                        {e.full_name || e.work_email}
                        <ChevronRight size={14} className="text-slate-500" />
                      </span>
                      <span className="mt-0.5 flex items-center gap-1 text-xs text-slate-400">
                        <Mail size={12} /> {e.work_email}
                        {!e.has_identity && <Chip tone="border-amber-400/30 bg-amber-400/10 text-amber-300">no account yet</Chip>}
                      </span>
                      {e.position && <span className="mt-0.5 block text-[11px] text-slate-500">{e.position}</span>}
                    </button>
                  </td>
                  <td className="py-3 pr-4 text-slate-300">
                    {e.department_name ?? <span className="text-slate-500">—</span>}
                    {e.manager_email && <span className="mt-0.5 block text-[11px] text-slate-500">reports to {e.manager_email}</span>}
                  </td>
                  <td className="py-3 pr-4">
                    <Chip tone={STATUS_TONE[e.employment_status]}>{e.employment_status}</Chip>
                    {e.expired_grants > 0 && (
                      <span className="mt-1 block text-[11px] text-slate-500">{e.expired_grants} expired grant{e.expired_grants === 1 ? '' : 's'}</span>
                    )}
                  </td>
                  <td className="py-3 pr-4">
                    {e.live_scopes.length === 0
                      ? <span className="text-xs text-slate-500">none — no access</span>
                      : (
                        <span className="flex max-w-[240px] flex-wrap gap-1">
                          {e.live_scopes.map(s => <Chip key={s} tone="border-sky-400/30 bg-sky-400/10 text-sky-200">{s}</Chip>)}
                        </span>
                      )}
                  </td>
                  <td className="py-3 pr-4 text-xs text-slate-400">
                    {e.open_assignments}
                    {e.overdue_assignments > 0 && (
                      <span className="ml-1 text-rose-300">({e.overdue_assignments} overdue)</span>
                    )}
                  </td>
                  <td className="py-3">
                    <div className="flex flex-wrap gap-1.5">
                      <button
                        onClick={() => { setGrantFor(e); setGrantScope(''); setGrantReason(''); setGrantDays('') }}
                        disabled={e.employment_status === 'offboarded'}
                        className="rounded-md border border-white/15 px-2 py-1 text-[11px] text-slate-200 hover:bg-white/10 disabled:opacity-40">
                        Grant scope
                      </button>
                      {e.employment_status === 'active' && (
                        <button
                          onClick={() => void withBusy(`susp-${e.id}`, async () => {
                            const reason = window.prompt(`Reason for suspending ${e.work_email}?`)
                            if (!reason) return
                            await suspendPlatformEmployee(e.id, reason)
                          }, 'Employee suspended. Every scope stops resolving immediately.')}
                          className="rounded-md border border-amber-400/30 px-2 py-1 text-[11px] text-amber-200 hover:bg-amber-400/10">
                          Suspend
                        </button>
                      )}
                      {e.employment_status === 'suspended' && (
                        <button
                          onClick={() => void withBusy(`reinst-${e.id}`, async () => {
                            const reason = window.prompt(`Reason for reinstating ${e.work_email}?`)
                            if (!reason) return
                            await reinstatePlatformEmployee(e.id, reason)
                          }, 'Employee reinstated. Revoked grants stay revoked.')}
                          className="rounded-md border border-emerald-400/30 px-2 py-1 text-[11px] text-emerald-200 hover:bg-emerald-400/10">
                          Reinstate
                        </button>
                      )}
                      {e.employment_status === 'invited' && (
                        <button
                          onClick={() => void withBusy(`act-${e.id}`, async () => {
                            await activatePlatformEmployee(e.id, 'activated from the workforce panel')
                          }, 'Employee activated.')}
                          className="rounded-md border border-sky-400/30 px-2 py-1 text-[11px] text-sky-200 hover:bg-sky-400/10">
                          Activate
                        </button>
                      )}
                      {e.employment_status !== 'offboarded' && (
                        <button
                          onClick={() => void withBusy(`off-${e.id}`, async () => {
                            const reason = window.prompt(`Offboarding ${e.work_email} revokes every scope and ends the employment record. Reason?`)
                            if (!reason) return
                            await offboardPlatformEmployee(e.id, reason)
                          }, 'Employee offboarded. History preserved.')}
                          className="rounded-md border border-rose-400/30 px-2 py-1 text-[11px] text-rose-200 hover:bg-rose-400/10">
                          Offboard
                        </button>
                      )}
                    </div>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </Panel>

      {grantFor && (
        <Panel
          title={`Grant authority — ${grantFor.full_name || grantFor.work_email}`}
          subtitle="A grant needs a business reason. Expiry is optional but recommended for temporary cover: an expired grant stops working without anyone having to remember."
          action={<button onClick={() => setGrantFor(null)} className="text-slate-400 hover:text-white" aria-label="Close"><X size={18} /></button>}
        >
          <form
            className="grid gap-3 sm:grid-cols-3"
            onSubmit={(ev) => {
              ev.preventDefault()
              void withBusy('grant', async () => {
                await grantPlatformScope({
                  employeeId: grantFor.id,
                  scopeKey: grantScope,
                  reason: grantReason,
                  expiresAt: grantDays ? new Date(Date.now() + Number(grantDays) * 86400000).toISOString() : null,
                })
                setGrantFor(null)
              }, 'Scope granted and recorded.')
            }}
          >
            <label className="text-xs text-slate-300 sm:col-span-2">
              Scope
              <select required value={grantScope} onChange={e => setGrantScope(e.target.value)}
                className="mt-1 w-full rounded-lg border border-white/15 bg-slate-950 px-3 py-2 text-sm text-white">
                <option value="">Choose a scope…</option>
                {data.scopes.map(s => (
                  <option key={s.scope_key} value={s.scope_key} disabled={s.owner_only}>
                    {s.scope_key} — {s.description}{s.owner_only ? ' (owner only)' : ''}
                  </option>
                ))}
              </select>
            </label>
            <label className="text-xs text-slate-300">
              Expires in (days)
              <input type="number" min="1" value={grantDays} onChange={e => setGrantDays(e.target.value)}
                placeholder="never"
                className="mt-1 w-full rounded-lg border border-white/15 bg-slate-950 px-3 py-2 text-sm text-white" />
            </label>
            <label className="text-xs text-slate-300 sm:col-span-3">
              Business reason (required)
              <input required minLength={3} value={grantReason} onChange={e => setGrantReason(e.target.value)}
                placeholder="e.g. covering the October reconciliation while Ada is on leave"
                className="mt-1 w-full rounded-lg border border-white/15 bg-slate-950 px-3 py-2 text-sm text-white" />
            </label>
            <div className="sm:col-span-3 flex justify-end gap-2">
              <button type="button" onClick={() => setGrantFor(null)}
                className="rounded-lg border border-white/15 px-3 py-2 text-sm text-slate-300">Cancel</button>
              <button type="submit" disabled={busy === 'grant' || !grantScope}
                className="rounded-lg bg-white px-3 py-2 text-sm font-medium text-slate-950 disabled:opacity-50">
                {busy === 'grant' ? 'Granting…' : 'Grant scope'}
              </button>
            </div>
          </form>
          {grantFor.live_scopes.length > 0 && (
            <div className="mt-4 border-t border-white/10 pt-3">
              <p className="text-xs text-slate-400">Already holding</p>
              <div className="mt-2 flex flex-wrap gap-1.5">
                {grantFor.live_scopes.map(s => <Chip key={s}>{s}</Chip>)}
              </div>
            </div>
          )}
        </Panel>
      )}

      <Panel
        title="Work assignments"
        subtitle="Work records the scope it needs; it never grants it. An assignee advances their own item, a supervisor approves or closes it."
        action={
          <button onClick={() => setAssignOpen(v => !v)}
            className="inline-flex items-center gap-2 rounded-lg border border-white/15 px-3 py-2 text-sm text-slate-200 hover:bg-white/5">
            <Plus size={15} /> Assign work
          </button>
        }
      >
        {assignOpen && (
          <form
            className="mb-5 grid gap-3 rounded-xl border border-white/10 bg-white/[0.02] p-4 sm:grid-cols-2"
            onSubmit={(ev) => {
              ev.preventDefault()
              void withBusy('assign', async () => {
                await createPlatformAssignment({
                  title: assignTitle.trim(),
                  assigneeId: assignAssignee || null,
                  departmentKey: assignDept || null,
                  requiredScope: assignScope || null,
                  dueAt: assignDue ? new Date(assignDue).toISOString() : null,
                  completionCriteria: assignCriteria.trim() || null,
                  approvalRequired: assignApproval,
                })
                setAssignTitle(''); setAssignAssignee(''); setAssignDept(''); setAssignScope('')
                setAssignDue(''); setAssignCriteria(''); setAssignOpen(false)
              }, 'Work assigned.')
            }}
          >
            <label className="text-xs text-slate-300 sm:col-span-2">
              Title
              <input required minLength={3} value={assignTitle} onChange={e => setAssignTitle(e.target.value)}
                className="mt-1 w-full rounded-lg border border-white/15 bg-slate-950 px-3 py-2 text-sm text-white" />
            </label>
            <label className="text-xs text-slate-300">
              Assignee
              <select value={assignAssignee} onChange={e => setAssignAssignee(e.target.value)}
                className="mt-1 w-full rounded-lg border border-white/15 bg-slate-950 px-3 py-2 text-sm text-white">
                <option value="">Unassigned</option>
                {activeEmployees.map(e => <option key={e.id} value={e.id}>{e.work_email}</option>)}
              </select>
            </label>
            <label className="text-xs text-slate-300">
              Department
              <select value={assignDept} onChange={e => setAssignDept(e.target.value)}
                className="mt-1 w-full rounded-lg border border-white/15 bg-slate-950 px-3 py-2 text-sm text-white">
                <option value="">—</option>
                {data.departments.filter(d => d.is_active).map(d => <option key={d.key} value={d.key}>{d.name}</option>)}
              </select>
            </label>
            <label className="text-xs text-slate-300">
              Scope this work needs
              <select value={assignScope} onChange={e => setAssignScope(e.target.value)}
                className="mt-1 w-full rounded-lg border border-white/15 bg-slate-950 px-3 py-2 text-sm text-white">
                <option value="">None</option>
                {data.scopes.filter(s => !s.owner_only).map(s => <option key={s.scope_key} value={s.scope_key}>{s.scope_key}</option>)}
              </select>
            </label>
            <label className="text-xs text-slate-300">
              Due
              <input type="datetime-local" value={assignDue} onChange={e => setAssignDue(e.target.value)}
                className="mt-1 w-full rounded-lg border border-white/15 bg-slate-950 px-3 py-2 text-sm text-white" />
            </label>
            <label className="text-xs text-slate-300 sm:col-span-2">
              Completion criteria
              <input value={assignCriteria} onChange={e => setAssignCriteria(e.target.value)}
                className="mt-1 w-full rounded-lg border border-white/15 bg-slate-950 px-3 py-2 text-sm text-white" />
            </label>
            <label className="flex items-center gap-2 text-xs text-slate-300 sm:col-span-2">
              <input type="checkbox" checked={assignApproval} onChange={e => setAssignApproval(e.target.checked)} />
              Requires supervisor approval before it can be closed
            </label>
            <div className="sm:col-span-2 flex justify-end gap-2">
              <button type="button" onClick={() => setAssignOpen(false)}
                className="rounded-lg border border-white/15 px-3 py-2 text-sm text-slate-300">Cancel</button>
              <button type="submit" disabled={busy === 'assign'}
                className="rounded-lg bg-white px-3 py-2 text-sm font-medium text-slate-950 disabled:opacity-50">
                {busy === 'assign' ? 'Assigning…' : 'Assign'}
              </button>
            </div>
          </form>
        )}

        {data.awaiting_approval.length === 0 ? (
          <p className="text-sm text-slate-400">Nothing is waiting for your approval.</p>
        ) : (
          <ul className="divide-y divide-white/5">
            {data.awaiting_approval.map(w => (
              <li key={w.id} className="flex flex-wrap items-center justify-between gap-3 py-3">
                <div>
                  <p className="text-sm text-white">{w.title}</p>
                  <p className="mt-0.5 text-xs text-slate-400">
                    {w.assignee_email ?? 'unassigned'}{w.department_key ? ` · ${w.department_key}` : ''}
                    {w.due_at ? ` · due ${formatDate(w.due_at)}` : ''}
                  </p>
                </div>
                <div className="flex items-center gap-2">
                  <Chip tone={ASSIGNMENT_TONE.submitted}>submitted</Chip>
                  <button
                    onClick={() => void withBusy(`ok-${w.id}`, async () => {
                      await updatePlatformAssignment({ assignmentId: w.id, status: 'approved' })
                    }, 'Approved.')}
                    className="inline-flex items-center gap-1 rounded-md border border-emerald-400/30 px-2 py-1 text-[11px] text-emerald-200 hover:bg-emerald-400/10">
                    <Check size={12} /> Approve
                  </button>
                  <button
                    onClick={() => void withBusy(`no-${w.id}`, async () => {
                      const why = window.prompt('Why is this being sent back?')
                      if (why === null) return
                      await updatePlatformAssignment({ assignmentId: w.id, status: 'rejected', evidence: why })
                    }, 'Sent back to the assignee.')}
                    className="inline-flex items-center gap-1 rounded-md border border-rose-400/30 px-2 py-1 text-[11px] text-rose-200 hover:bg-rose-400/10">
                    <X size={12} /> Send back
                  </button>
                </div>
              </li>
            ))}
          </ul>
        )}
      </Panel>

      <Panel
        title="Departments"
        subtitle="A department groups work. Its head sees that department's work — headship never confers a platform scope."
      >
        <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
          {data.departments.map(d => (
            <div key={d.id} className="rounded-xl border border-white/10 bg-white/[0.02] p-3">
              <div className="flex items-center justify-between">
                <p className="text-sm font-medium text-white">{d.name}</p>
                {!d.is_active && <Chip>inactive</Chip>}
              </div>
              <p className="mt-0.5 text-[11px] text-slate-500">{d.key}</p>
              <p className="mt-2 flex items-center gap-3 text-[11px] text-slate-400">
                <span className="inline-flex items-center gap-1"><Users size={12} /> {d.headcount}</span>
                <span className="inline-flex items-center gap-1">
                  <ShieldCheck size={12} /> {d.head_email ?? 'no head'}
                </span>
              </p>
            </div>
          ))}
        </div>
        <form
          className="mt-4 grid gap-3 rounded-xl border border-white/10 bg-white/[0.02] p-4 sm:grid-cols-4"
          onSubmit={(ev) => {
            ev.preventDefault()
            void withBusy('dept', async () => {
              await upsertPlatformDepartment({
                key: deptKey.trim().toLowerCase(),
                name: deptName.trim(),
                headEmployeeId: deptHead || null,
              })
              setDeptKey(''); setDeptName(''); setDeptHead('')
            }, 'Department saved.')
          }}
        >
          <label className="text-xs text-slate-300">
            Key
            <input required pattern="[a-z][a-z0-9_]{1,40}" value={deptKey} onChange={e => setDeptKey(e.target.value)}
              placeholder="partnerships"
              className="mt-1 w-full rounded-lg border border-white/15 bg-slate-950 px-3 py-2 text-sm text-white" />
          </label>
          <label className="text-xs text-slate-300">
            Name
            <input required value={deptName} onChange={e => setDeptName(e.target.value)}
              className="mt-1 w-full rounded-lg border border-white/15 bg-slate-950 px-3 py-2 text-sm text-white" />
          </label>
          <label className="text-xs text-slate-300">
            Head
            <select value={deptHead} onChange={e => setDeptHead(e.target.value)}
              className="mt-1 w-full rounded-lg border border-white/15 bg-slate-950 px-3 py-2 text-sm text-white">
              <option value="">—</option>
              {activeEmployees.map(e => <option key={e.id} value={e.id}>{e.work_email}</option>)}
            </select>
          </label>
          <div className="flex items-end">
            <button type="submit" disabled={busy === 'dept'}
              className="w-full rounded-lg bg-white px-3 py-2 text-sm font-medium text-slate-950 disabled:opacity-50">
              {busy === 'dept' ? 'Saving…' : 'Save department'}
            </button>
          </div>
        </form>
      </Panel>

      {data.expiring_within_30d.length > 0 && (
        <Panel title="Authority expiring soon" subtitle="Grants that will stop working within 30 days. Renew deliberately or let them lapse.">
          <ul className="divide-y divide-white/5 text-sm">
            {data.expiring_within_30d.map(g => (
              <li key={g.grant_id} className="flex items-center justify-between gap-3 py-2">
                <span className="text-slate-200">{g.employee_email}</span>
                <Chip tone="border-sky-400/30 bg-sky-400/10 text-sky-200">{g.scope_key}</Chip>
                <span className="inline-flex items-center gap-1 text-xs text-amber-300">
                  <Clock size={12} /> {formatDate(g.expires_at)}
                </span>
              </li>
            ))}
          </ul>
        </Panel>
      )}

      {detail && (
        <Panel
          title={detail.employee?.full_name || detail.employee?.work_email || 'Employee'}
          subtitle="Authority history, work and audit evidence. Expired and revoked grants stay listed — they are the record of what was held and why it stopped."
          action={<button onClick={() => setDetail(null)} className="text-slate-400 hover:text-white" aria-label="Close"><X size={18} /></button>}
        >
          <div className="grid gap-4 lg:grid-cols-2">
            <div>
              <h3 className="text-xs uppercase tracking-wide text-slate-500">Grants</h3>
              {detail.grants.length === 0 ? (
                <p className="mt-2 text-sm text-slate-400">No grant has ever been issued to this employee.</p>
              ) : (
                <ul className="mt-2 space-y-2">
                  {detail.grants.map(g => (
                    <li key={g.grant_id} className="rounded-lg border border-white/10 bg-white/[0.02] p-3">
                      <div className="flex items-center justify-between gap-2">
                        <span className="text-sm text-white">{g.scope_key}</span>
                        <Chip tone={g.state === 'live' ? 'border-emerald-400/30 bg-emerald-400/10 text-emerald-300'
                          : g.state === 'expired' ? 'border-amber-400/30 bg-amber-400/10 text-amber-300'
                          : 'border-white/15 bg-white/5 text-slate-400'}>{g.state}</Chip>
                      </div>
                      <p className="mt-1 text-[11px] text-slate-400">{g.reason}</p>
                      <p className="mt-1 text-[11px] text-slate-500">
                        granted {formatDateTime(g.granted_at)}
                        {g.granted_by_email ? ` by ${g.granted_by_email}` : ''}
                        {g.expires_at ? ` · expires ${formatDateTime(g.expires_at)}` : ''}
                        {g.revoked_at ? ` · revoked ${formatDateTime(g.revoked_at)}` : ''}
                      </p>
                      {g.state === 'live' && (
                        <button
                          onClick={() => void withBusy(`revoke-${g.grant_id}`, async () => {
                            const why = window.prompt(`Reason for revoking ${g.scope_key}?`)
                            if (!why) return
                            await revokePlatformScope(g.grant_id, why)
                            if (detail.employee) await openDetail(detail.employee.id)
                          }, 'Scope revoked. It stops working on the next call.')}
                          className="mt-2 inline-flex items-center gap-1 rounded-md border border-rose-400/30 px-2 py-1 text-[11px] text-rose-200 hover:bg-rose-400/10">
                          <UserMinus size={12} /> Revoke
                        </button>
                      )}
                    </li>
                  ))}
                </ul>
              )}

              {detail.can_manage && detail.employee && (
                <form
                  className="mt-4 grid gap-2 rounded-xl border border-white/10 bg-white/[0.02] p-3"
                  onSubmit={(ev) => {
                    ev.preventDefault()
                    const form = ev.currentTarget
                    const dept = (form.elements.namedItem('dept') as HTMLSelectElement).value
                    const pos = (form.elements.namedItem('pos') as HTMLInputElement).value
                    void withBusy('profile', async () => {
                      await setPlatformEmployeeProfile({
                        employeeId: detail.employee!.id,
                        departmentKey: dept || null,
                        position: pos || null,
                      })
                      await openDetail(detail.employee!.id)
                    }, 'Reporting structure updated.')
                  }}
                >
                  <p className="text-xs uppercase tracking-wide text-slate-500">Reporting structure</p>
                  <select name="dept" defaultValue={detail.employee.department_key ?? ''}
                    className="rounded-lg border border-white/15 bg-slate-950 px-3 py-2 text-sm text-white">
                    <option value="">No department</option>
                    {data.departments.filter(d => d.is_active).map(d => (
                      <option key={d.key} value={d.key}>{d.name}</option>
                    ))}
                  </select>
                  <input name="pos" defaultValue={detail.employee.position ?? ''} placeholder="Position"
                    className="rounded-lg border border-white/15 bg-slate-950 px-3 py-2 text-sm text-white" />
                  <button type="submit" disabled={busy === 'profile'}
                    className="rounded-lg border border-white/15 px-3 py-2 text-sm text-slate-200 hover:bg-white/5 disabled:opacity-50">
                    Save
                  </button>
                </form>
              )}
            </div>

            <div>
              <h3 className="text-xs uppercase tracking-wide text-slate-500">Work</h3>
              {detail.assignments.length === 0 ? (
                <p className="mt-2 text-sm text-slate-400">No work has been assigned to this employee.</p>
              ) : (
                <ul className="mt-2 space-y-2">
                  {detail.assignments.map(w => (
                    <li key={w.id} className="rounded-lg border border-white/10 bg-white/[0.02] p-3">
                      <div className="flex items-center justify-between gap-2">
                        <span className="text-sm text-white">{w.title}</span>
                        <Chip tone={ASSIGNMENT_TONE[w.status]}>{w.status}</Chip>
                      </div>
                      <p className="mt-1 text-[11px] text-slate-500">
                        {w.priority} priority
                        {w.due_at ? ` · due ${formatDate(w.due_at)}` : ''}
                        {w.required_scope ? ` · needs ${w.required_scope}` : ''}
                      </p>
                      {w.evidence && <p className="mt-1 text-[11px] text-slate-400">Evidence: {w.evidence}</p>}
                      {w.blocker_reason && <p className="mt-1 text-[11px] text-amber-300">Blocked: {w.blocker_reason}</p>}
                    </li>
                  ))}
                </ul>
              )}

              <h3 className="mt-5 text-xs uppercase tracking-wide text-slate-500">Audit evidence</h3>
              {detail.audit.length === 0 ? (
                <p className="mt-2 text-sm text-slate-400">No administrative action has touched this record yet.</p>
              ) : (
                <ul className="mt-2 space-y-1.5 text-[11px]">
                  {detail.audit.slice(0, 25).map(a => (
                    <li key={a.id} className="flex flex-wrap items-baseline gap-2 rounded border border-white/5 bg-white/[0.02] px-2 py-1.5">
                      <span className="text-slate-500">{formatDateTime(a.occurred_at)}</span>
                      <span className="text-slate-200">{a.action}</span>
                      <span className={a.outcome === 'denied' ? 'text-rose-300' : a.outcome === 'failed' ? 'text-amber-300' : 'text-emerald-300'}>
                        {a.outcome}
                      </span>
                      <span className="text-slate-400">{a.reason}</span>
                      {a.actor_email && <span className="text-slate-500">by {a.actor_email}</span>}
                    </li>
                  ))}
                </ul>
              )}
            </div>
          </div>
        </Panel>
      )}
    </div>
  )
}
