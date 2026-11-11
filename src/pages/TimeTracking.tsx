import { formatDate, formatTime } from '../lib/format'
import { useState, useEffect, useRef } from 'react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useActiveWorkspaceStaff } from '../lib/useActiveWorkspaceStaff'
import { useToast } from '../components/Toast'
import { AvenizeState } from '../components/AvenizeState'
import { AvenizePageHeader } from '../components/AvenizePageHeader'
import EntitlementGate from '../components/EntitlementGate'
import {
  Clock, Play, Square, Plus, Calendar, ChevronLeft, ChevronRight,
  CheckCircle2, Plane, Heart, User, TrendingUp, Target, Send
} from 'lucide-react'

type TimeEntry = {
  id: string
  description: string | null
  start_time: string
  end_time: string | null
  duration_minutes: number | null
  billable: boolean
  tags: string[]
  task?: { title: string }
  project?: { name: string }
}

type DailySummary = {
  date: string
  total_minutes: number
  billable_minutes: number
  non_billable_minutes: number
  target_minutes: number
  goal_met: boolean
}

const WEEKDAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']
const LEAVE_TYPES = [
  { value: 'vacation', label: 'Vacation', icon: Plane, color: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]' },
  { value: 'sick', label: 'Sick Leave', icon: Heart, color: 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]' },
  { value: 'personal', label: 'Personal', icon: User, color: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]' },
  { value: 'unpaid', label: 'Unpaid', icon: Clock, color: 'bg-[var(--av-surface-elevated)] text-[var(--av-text)]' },
]

export default function TimeTracking() {
  const { staff } = useAuth()
  const { businessId, activeStaffId, staffMembershipCount, loading: workspaceStaffLoading, error: workspaceStaffError } = useActiveWorkspaceStaff()
  const legacyRpcSafe = Boolean(businessId && activeStaffId && staff?.id === activeStaffId && staff?.business_id === businessId && staffMembershipCount === 1)
  const requestIdRef = useRef(0)
  const { showToast } = useToast()
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [activeEntry, setActiveEntry] = useState<TimeEntry | null>(null)
  const [entries, setEntries] = useState<TimeEntry[]>([])
  const [summaries, setSummaries] = useState<DailySummary[]>([])
  const [weekStart, setWeekStart] = useState(getWeekStart(new Date()))
  const [showManualModal, setShowManualModal] = useState(false)
  const [showTimeOffModal, setShowTimeOffModal] = useState(false)
  const [elapsed, setElapsed] = useState(0)
  const [saving, setSaving] = useState(false)
  const [timesheet, setTimesheet] = useState<{
    id: string; status: string; total_minutes: number; billable_minutes: number;
  } | null>(null)
  const [submitting, setSubmitting] = useState(false)

  // Manual entry form
  const [manualForm, setManualForm] = useState({
    description: '',
    date: new Date().toISOString().split('T')[0],
    startTime: '09:00',
    endTime: '17:00',
    billable: true,
  })

  // Time off form
  const [timeOffForm, setTimeOffForm] = useState({
    leaveType: 'vacation',
    startDate: '',
    endDate: '',
    reason: '',
  })

  function getWeekStart(date: Date): Date {
    const d = new Date(date)
    const day = d.getDay()
    d.setDate(d.getDate() - day)
    d.setHours(0, 0, 0, 0)
    return d
  }

  function formatElapsed(seconds: number): string {
    const h = Math.floor(seconds / 3600)
    const m = Math.floor((seconds % 3600) / 60)
    const s = seconds % 60
    return `${h.toString().padStart(2, '0')}:${m.toString().padStart(2, '0')}:${s.toString().padStart(2, '0')}`
  }

  async function loadData() {
    const requestId = ++requestIdRef.current
    const targetBusinessId = businessId
    const targetStaffId = activeStaffId
    if (!targetBusinessId || !targetStaffId) {
      setActiveEntry(null)
      setEntries([])
      setSummaries([])
      setTimesheet(null)
      setLoadError(workspaceStaffError ?? 'Choose a workspace with a linked employee profile to view time records.')
      setLoading(false)
      return
    }
    setLoading(true)
    setLoadError(null)
    try {
      const { data: active, error: activeError } = await supabase.from('time_entries').select('*')
        .eq('business_id', targetBusinessId).eq('staff_id', targetStaffId).eq('status', 'active').maybeSingle()
      if (activeError) throw activeError
      if (requestId !== requestIdRef.current) return
      if (active) {
        setActiveEntry(active as TimeEntry)
        setElapsed(Math.floor((Date.now() - new Date(active.start_time).getTime()) / 1000))
      } else {
        setActiveEntry(null)
        setElapsed(0)
      }
      const startDate = weekStart.toISOString().split('T')[0]
      const endDate = new Date(weekStart.getTime() + 6 * 86400000).toISOString().split('T')[0]
      const endExclusive = new Date(weekStart.getTime() + 7 * 86400000).toISOString()
      const { data: entriesData, error: entriesError } = await supabase.from('time_entries')
        .select('*, task:tasks(title), project:projects(name)')
        .eq('business_id', targetBusinessId).eq('staff_id', targetStaffId)
        .gte('start_time', startDate).lt('start_time', endExclusive)
        .order('start_time', { ascending: false })
      if (entriesError) throw entriesError
      if (requestId !== requestIdRef.current) return
      setEntries((entriesData ?? []) as any[])
      const { data: summaryData, error: summaryError } = await supabase.from('daily_time_summaries')
        .select('*').eq('business_id', targetBusinessId).eq('staff_id', targetStaffId)
        .gte('date', startDate).lte('date', endDate).order('date')
      if (summaryError) throw summaryError
      if (requestId !== requestIdRef.current) return
      setSummaries((summaryData ?? []) as DailySummary[])
      const ws = weekStart.toISOString().split('T')[0]
      const { data: ts, error: timesheetError } = await supabase.from('timesheets')
        .select('id, status, total_minutes, billable_minutes')
        .eq('business_id', targetBusinessId).eq('staff_id', targetStaffId).eq('week_start', ws).maybeSingle()
      if (timesheetError) throw timesheetError
      if (requestId !== requestIdRef.current) return
      setTimesheet(ts as any)
    } catch (error) {
      if (requestId !== requestIdRef.current) return
      console.error('Time tracking data could not be loaded:', error)
      setLoadError('Time entries, daily summaries or timesheet status could not be loaded. Existing records have been preserved.')
    } finally {
      if (requestId === requestIdRef.current) setLoading(false)
    }
  }
  // Timer effect
  useEffect(() => {
    if (!activeEntry) return
    const interval = setInterval(() => {
      const start = new Date(activeEntry.start_time).getTime()
      setElapsed(Math.floor((Date.now() - start) / 1000))
    }, 1000)
    return () => clearInterval(interval)
  }, [activeEntry])

  async function handleStart() {
    if (!legacyRpcSafe) { showToast('Timer actions are paused here because the current server timer is tied to your primary employee membership. Use that workspace until the workspace-safe timer update is released.', 'error'); return }
    setSaving(true)
    const { error } = await supabase.rpc('start_time_tracking', {
      p_description: 'Working...',
    })
    if (error) {
      showToast('Failed to start', 'error')
    } else {
      showToast('Timer started!', 'success')
      loadData()
    }
    setSaving(false)
  }

  async function handleStop() {
    if (!legacyRpcSafe) { showToast('Timer actions are paused here because the current server timer is tied to your primary employee membership.', 'error'); return }
    setSaving(true)
    const { error } = await supabase.rpc('stop_time_tracking')
    if (error) {
      showToast('Failed to stop', 'error')
    } else {
      showToast(`Logged ${Math.floor(elapsed / 60)} minutes`, 'success')
      setActiveEntry(null)
      setElapsed(0)
      loadData()
    }
    setSaving(false)
  }

  async function handleAddManual() {
    if (!legacyRpcSafe) { showToast('Manual time entry is paused until this workspace has a workspace-safe time-tracking action.', 'error'); return }
    setSaving(true)
    const startTime = `${manualForm.date}T${manualForm.startTime}:00`
    const endTime = `${manualForm.date}T${manualForm.endTime}:00`

    const { error } = await supabase.rpc('add_manual_time_entry', {
      p_description: manualForm.description,
      p_start_time: startTime,
      p_end_time: endTime,
      p_billable: manualForm.billable,
    })

    if (error) {
      showToast('Failed to add entry', 'error')
    } else {
      showToast('Time entry added!', 'success')
      setShowManualModal(false)
      loadData()
    }
    setSaving(false)
  }

  async function handleRequestTimeOff() {
    if (!legacyRpcSafe) { showToast('Time-off requests are paused until the workspace-safe HR action is available.', 'error'); return }
    if (!timeOffForm.startDate || !timeOffForm.endDate) {
      showToast('Select dates', 'error')
      return
    }

    setSaving(true)
    const { error } = await supabase.rpc('request_time_off', {
      p_leave_type: timeOffForm.leaveType,
      p_start_date: timeOffForm.startDate,
      p_end_date: timeOffForm.endDate,
      p_reason: timeOffForm.reason || null,
    })

    if (error) {
      showToast('Failed to request', 'error')
    } else {
      showToast('Time off requested!', 'success')
      setShowTimeOffModal(false)
      setTimeOffForm({ leaveType: 'vacation', startDate: '', endDate: '', reason: '' })
    }
    setSaving(false)
  }

  // Submit the current week's entries as a timesheet for manager approval.
  // Uses the submit_timesheet RPC which flips status, recomputes totals,
  // links entries, and creates an approvals-engine request.
  async function submitWeek() {
    if (!legacyRpcSafe || !businessId || !activeStaffId) { showToast('Timesheet submission is paused until workspace-safe approval actions are available.', 'error'); return }
    if (entries.length === 0) { showToast('No time to submit this week', 'error'); return }
    if (timesheet?.status === 'submitted') { showToast('Already submitted', 'error'); return }
    setSubmitting(true)
    try {
      const ws = weekStart.toISOString().split('T')[0]
      const we = new Date(weekStart.getTime() + 6 * 86400000).toISOString().split('T')[0]
      // Upsert the timesheet row (draft if first submit, reopen if rejected).
      const { data: ts, error: tsErr } = await supabase
        .from('timesheets')
        .upsert({
          business_id: businessId, staff_id: activeStaffId,
          week_start: ws, week_end: we, status: 'draft',
        }, { onConflict: 'staff_id,week_start' })
        .select('id')
        .single()
      if (tsErr) throw tsErr
      // Attach this week's entries to the timesheet so totals lock.
      const { error: attachErr } = await supabase.from('time_entries')
        .update({ timesheet_id: ts.id })
        .eq('business_id', businessId)
        .eq('staff_id', activeStaffId)
        .gte('start_time', ws)
        .lte('start_time', we + 'T23:59:59')
      // Submitting with unattached entries would lock a timesheet whose totals
      // are wrong, so stop rather than proceed.
      if (attachErr) throw attachErr
      const { error: rpcErr } = await supabase.rpc('submit_timesheet', {
        p_timesheet_id: ts.id, p_submitter_id: activeStaffId,
      })
      if (rpcErr) throw rpcErr
      showToast('Week submitted for approval', 'success')
      loadData()
    } catch (e) {
      console.error('submitWeek failed', e)
      showToast('Could not submit timesheet', 'error')
    } finally {
      setSubmitting(false)
    }
  }

  // Manager-side approve/reject (the action handler in Approvals calls the
  // decide_timesheet RPC; this UI button is a convenience for managers).
  async function decideTimesheet(decision: 'approved' | 'rejected') {
    if (!legacyRpcSafe || !activeStaffId || !timesheet) { showToast('Timesheet decisions are paused until workspace-safe approval actions are available.', 'error'); return }
    const reason = decision === 'rejected'
      ? prompt('Reason for rejection?') || ''
      : ''
    setSubmitting(true)
    try {
      const { error } = await supabase.rpc('decide_timesheet', {
        p_timesheet_id: timesheet.id, p_decision: decision,
        p_approver_id: activeStaffId, p_reason: reason,
      })
      if (error) throw error
      showToast(decision === 'approved' ? 'Timesheet approved' : 'Timesheet rejected', 'info')
      loadData()
    } catch (e) {
      console.error('decideTimesheet failed', e)
      showToast('Could not update timesheet', 'error')
    } finally {
      setSubmitting(false)
    }
  }

  const weekDays = Array.from({ length: 7 }, (_, i) => {
    const date = new Date(weekStart.getTime() + i * 24 * 60 * 60 * 1000)
    const summary = summaries.find((s) => s.date === date.toISOString().split('T')[0])
    return { date, summary, isToday: date.toDateString() === new Date().toDateString() }
  })

  const weekTotal = summaries.reduce((sum, s) => sum + s.total_minutes, 0)

  if (loading) return <EntitlementGate feature="time_tracking" modal={true}><AvenizeState kind="loading" title="Loading time records" description="Checking your active timer, weekly entries and timesheet." /></EntitlementGate>
  if (loadError) return <EntitlementGate feature="time_tracking" modal={true}><AvenizeState kind="error" title="Time records are unavailable" description={loadError} action={{ label: 'Try again', onClick: () => void loadData() }} /></EntitlementGate>

  return (
    <EntitlementGate feature="time_tracking" modal={true}>
    <div className="pb-20">
      {!workspaceStaffLoading && (!activeStaffId || workspaceStaffError) && <AvenizeState kind="partial" compact title="Employee profile needed" description={workspaceStaffError ?? 'Link your employee profile to this workspace to view your time records.'} />}
      {!workspaceStaffLoading && activeStaffId && !legacyRpcSafe && <AvenizeState kind="partial" compact title="Some time actions are temporarily limited" description="Time records are scoped to this workspace. The current timer, manual-entry, leave and timesheet RPCs still resolve your primary employee membership, so those actions are paused in this workspace until the server-side workspace upgrade is completed." />}
      <AvenizePageHeader title="Time Tracking" description="Track your work hours and request time off">
        <div className="flex gap-2">
          <button
            onClick={() => setShowManualModal(true)} disabled={!legacyRpcSafe}
            className="flex items-center gap-2 px-3 py-2 rounded-lg border border-[var(--av-border)] text-sm"
          >
            <Plus size={14} />
            Manual
          </button>
          <button
            onClick={() => setShowTimeOffModal(true)} disabled={!legacyRpcSafe}
            className="flex items-center gap-2 px-3 py-2 rounded-lg border border-[var(--av-border)] text-sm"
          >
            <Calendar size={14} />
            Time Off
          </button>
        </div>
      </AvenizePageHeader>

      {/* Timer Card */}
      <div className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-6 mb-6">
        <div className="text-center">
          <div className="text-5xl font-mono font-bold text-[var(--av-text)] mb-4">
            {formatElapsed(elapsed)}
          </div>
          <div className="flex justify-center gap-3">
            {activeEntry ? (
              <button
                onClick={handleStop} disabled={saving || !legacyRpcSafe}
                disabled={saving}
                className="flex items-center gap-2 px-6 py-3 rounded-xl bg-[var(--av-danger-soft)]0 text-white font-medium disabled:opacity-50"
              >
                <Square size={18} />
                Stop
              </button>
            ) : (
              <button
                onClick={handleStart} disabled={saving || !legacyRpcSafe}
                disabled={saving}
                className="flex items-center gap-2 px-6 py-3 rounded-xl avenize-gradient text-white font-medium disabled:opacity-50"
              >
                <Play size={18} />
                Start Timer
              </button>
            )}
          </div>
          {activeEntry && (
            <p className="text-sm text-[var(--av-text)] mt-3">
              {activeEntry.description || 'Tracking time...'}
            </p>
          )}
        </div>
      </div>

      {/* Week Navigation */}
      <div className="flex items-center justify-between mb-4">
        <button
          onClick={() => setWeekStart(new Date(weekStart.getTime() - 7 * 24 * 60 * 60 * 1000))}
          className="p-2 rounded-lg hover:bg-black/[0.05]"
        >
          <ChevronLeft size={20} />
        </button>
        <div className="flex items-center gap-3">
          <h2 className="font-medium">
            {formatDate(weekStart, { month: 'long', day: 'numeric' })} -{' '}
            {formatDate(new Date(weekStart.getTime() + 6 * 24 * 60 * 60 * 1000), { month: 'long', day: 'numeric', year: 'numeric' })}
          </h2>
          {timesheet && (
            <span className={`px-2.5 py-0.5 rounded-full text-xs font-medium ${
              timesheet.status === 'approved' ? 'bg-[var(--av-success-soft)] text-[var(--av-success)]' :
              timesheet.status === 'submitted' ? 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]' :
              timesheet.status === 'rejected' ? 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]' :
              'bg-[var(--av-surface-2)] text-[var(--av-text-secondary)]'
            }`}>
              {timesheet.status === 'reopened' ? 'needs edits' : timesheet.status}
            </span>
          )}
        </div>
        <button
          onClick={() => setWeekStart(new Date(weekStart.getTime() + 7 * 24 * 60 * 60 * 1000))}
          className="p-2 rounded-lg hover:bg-black/[0.05]"
        >
          <ChevronRight size={20} />
        </button>
      </div>

      {/* Timesheet approval actions */}
      <div className="flex items-center justify-end gap-2 mb-4">
        {!timesheet || timesheet.status === 'draft' || timesheet.status === 'reopened' ? (
          <button
            onClick={submitWeek} disabled={submitting || !legacyRpcSafe}
            disabled={submitting || entries.length === 0}
            className="flex items-center gap-2 px-4 py-2 bg-[var(--av-primary)] text-white rounded-xl text-sm font-medium hover:bg-[var(--av-primary-hover)] disabled:opacity-50 transition"
          >
            <Send size={16} />
            Submit Week for Approval
          </button>
        ) : timesheet.status === 'submitted' ? (
          <>
            <button
              onClick={() => decideTimesheet('approved')} disabled={submitting || !legacyRpcSafe}
              disabled={submitting}
              className="flex items-center gap-2 px-4 py-2 bg-[var(--av-success)] text-white rounded-xl text-sm font-medium hover:opacity-90 disabled:opacity-50 transition"
            >
              <CheckCircle2 size={16} /> Approve
            </button>
            <button
              onClick={() => decideTimesheet('rejected')} disabled={submitting || !legacyRpcSafe}
              disabled={submitting}
              className="flex items-center gap-2 px-4 py-2 bg-[var(--av-error)] text-white rounded-xl text-sm font-medium hover:opacity-90 disabled:opacity-50 transition"
            >
              Reject
            </button>
          </>
        ) : null}
      </div>


      {/* Week Overview */}
      <div className="grid grid-cols-7 gap-2 mb-6">
        {weekDays.map(({ date, summary, isToday }) => (
          <div
            key={date.toISOString()}
            className={`p-3 rounded-xl text-center ${
              isToday ? 'avenize-gradient text-white' : 'bg-[var(--av-surface-elevated)] border border-[var(--av-border)]'
            }`}
          >
            <p className={`text-xs ${isToday ? 'text-white/80' : 'text-[var(--av-text)]'}`}>
              {WEEKDAYS[date.getDay()]}
            </p>
            <p className="text-lg font-bold">{date.getDate()}</p>
            <p className={`text-xs ${isToday ? 'text-white/80' : 'text-[var(--av-text)]'}`}>
              {summary ? `${Math.round(summary.total_minutes / 60)}h` : '—'}
            </p>
            {summary?.goal_met && (
              <CheckCircle2 size={14} className={`mx-auto mt-1 ${isToday ? 'text-white' : 'text-[var(--av-success)]'}`} />
            )}
          </div>
        ))}
      </div>

      {/* Week Summary */}
      <div className="grid grid-cols-3 gap-4 mb-6">
        <div className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] p-4">
          <div className="flex items-center gap-2 text-[var(--av-text)] mb-1">
            <Clock size={16} />
            <span className="text-xs">Total Hours</span>
          </div>
          <p className="text-2xl font-bold">{(weekTotal / 60).toFixed(1)}</p>
        </div>
        <div className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] p-4">
          <div className="flex items-center gap-2 text-[var(--av-text)] mb-1">
            <Target size={16} />
            <span className="text-xs">Target</span>
          </div>
          <p className="text-2xl font-bold">40h</p>
        </div>
        <div className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] p-4">
          <div className="flex items-center gap-2 text-[var(--av-text)] mb-1">
            <TrendingUp size={16} />
            <span className="text-xs">Progress</span>
          </div>
          <p className="text-2xl font-bold text-[var(--av-success)]">
            {Math.round((weekTotal / (40 * 60)) * 100)}%
          </p>
        </div>
      </div>

      {/* Today's Entries */}
      <h3 className="font-medium mb-3">This Week's Entries</h3>
      <div className="space-y-2">
        {entries.length === 0 ? (
          <div className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] p-6 text-center">
            <Clock className="w-10 h-10 mx-auto text-[var(--av-text-muted)] mb-2" />
            <p className="text-[var(--av-text)]">No time entries this week</p>
          </div>
        ) : (
          entries.map((entry) => (
            <div key={entry.id} className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] p-4">
              <div className="flex items-center justify-between">
                <div className="flex items-center gap-3">
                  <div className="w-10 h-10 rounded-xl bg-[var(--av-primary-soft)] flex items-center justify-center">
                    <Clock size={18} className="text-[var(--av-primary)]" />
                  </div>
                  <div>
                    <p className="font-medium">{entry.description || 'No description'}</p>
                    <p className="text-sm text-[var(--av-text)]">
                      {formatDate(new Date(entry.start_time))} •{' '}
                      {formatTime(entry.start_time)} -{' '}
                      {entry.end_time ? formatTime(entry.end_time) : 'now'}
                    </p>
                  </div>
                </div>
                <div className="text-right">
                  <p className="font-semibold">
                    {entry.duration_minutes ? `${Math.round(entry.duration_minutes / 60 * 10) / 10}h` : 'Active'}
                  </p>
                  <span className={`text-xs px-2 py-0.5 rounded-full ${
                    entry.billable ? 'bg-[var(--av-success-soft)] text-[var(--av-success)]' : 'bg-[var(--av-surface-elevated)] text-[var(--av-text)]'
                  }`}>
                    {entry.billable ? 'Billable' : 'Non-billable'}
                  </span>
                </div>
              </div>
            </div>
          ))
        )}
      </div>

      {/* Manual Entry Modal */}
      {showManualModal && (
        <div className="fixed inset-0 bg-black/50 flex items-center justify-center z-50 p-4">
          <div className="bg-[var(--av-surface-elevated)] rounded-2xl w-full max-w-md shadow-xl">
            <div className="p-6 border-b border-[var(--av-border)]">
              <h2 className="font-semibold">Add Manual Entry</h2>
            </div>
            <div className="p-6 space-y-4">
              <div>
                <label className="text-sm font-medium block mb-1">Description</label>
                <input
                  value={manualForm.description}
                  onChange={(e) => setManualForm({ ...manualForm, description: e.target.value })}
                  placeholder="What did you work on?"
                  className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)]"
                />
              </div>
              <div>
                <label className="text-sm font-medium block mb-1">Date</label>
                <input
                  type="date"
                  value={manualForm.date}
                  onChange={(e) => setManualForm({ ...manualForm, date: e.target.value })}
                  className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)]"
                />
              </div>
              <div className="grid grid-cols-2 gap-4">
                <div>
                  <label className="text-sm font-medium block mb-1">Start Time</label>
                  <input
                    type="time"
                    value={manualForm.startTime}
                    onChange={(e) => setManualForm({ ...manualForm, startTime: e.target.value })}
                    className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)]"
                  />
                </div>
                <div>
                  <label className="text-sm font-medium block mb-1">End Time</label>
                  <input
                    type="time"
                    value={manualForm.endTime}
                    onChange={(e) => setManualForm({ ...manualForm, endTime: e.target.value })}
                    className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)]"
                  />
                </div>
              </div>
              <label className="flex items-center gap-2 cursor-pointer">
                <input
                  type="checkbox"
                  checked={manualForm.billable}
                  onChange={(e) => setManualForm({ ...manualForm, billable: e.target.checked })}
                  className="rounded"
                />
                <span className="text-sm">Billable hours</span>
              </label>
            </div>
            <div className="px-6 py-4 border-t border-[var(--av-border)] flex justify-end gap-2">
              <button onClick={() => setShowManualModal(false)} className="px-4 py-2 rounded-lg border border-[var(--av-border)]">
                Cancel
              </button>
              <button onClick={handleAddManual} disabled={saving} className="px-4 py-2 rounded-lg avenize-gradient text-white font-medium disabled:opacity-50">
                {saving ? 'Adding...' : 'Add Entry'}
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Time Off Modal */}
      {showTimeOffModal && (
        <div className="fixed inset-0 bg-black/50 flex items-center justify-center z-50 p-4">
          <div className="bg-[var(--av-surface-elevated)] rounded-2xl w-full max-w-md shadow-xl">
            <div className="p-6 border-b border-[var(--av-border)]">
              <h2 className="font-semibold">Request Time Off</h2>
            </div>
            <div className="p-6 space-y-4">
              <div>
                <label className="text-sm font-medium block mb-1">Leave Type</label>
                <div className="grid grid-cols-2 gap-2">
                  {LEAVE_TYPES.map((type) => {
                    const Icon = type.icon
                    return (
                      <button
                        key={type.value}
                        onClick={() => setTimeOffForm({ ...timeOffForm, leaveType: type.value })}
                        className={`p-3 rounded-xl border text-left ${
                          timeOffForm.leaveType === type.value
                            ? `${type.color} border-transparent`
                            : 'border-[var(--av-border)]'
                        }`}
                      >
                        <Icon size={18} className="mb-1" />
                        <p className="text-sm font-medium">{type.label}</p>
                      </button>
                    )
                  })}
                </div>
              </div>
              <div className="grid grid-cols-2 gap-4">
                <div>
                  <label className="text-sm font-medium block mb-1">Start Date</label>
                  <input
                    type="date"
                    value={timeOffForm.startDate}
                    onChange={(e) => setTimeOffForm({ ...timeOffForm, startDate: e.target.value })}
                    className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)]"
                  />
                </div>
                <div>
                  <label className="text-sm font-medium block mb-1">End Date</label>
                  <input
                    type="date"
                    value={timeOffForm.endDate}
                    onChange={(e) => setTimeOffForm({ ...timeOffForm, endDate: e.target.value })}
                    className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)]"
                  />
                </div>
              </div>
              <div>
                <label className="text-sm font-medium block mb-1">Reason (optional)</label>
                <textarea
                  value={timeOffForm.reason}
                  onChange={(e) => setTimeOffForm({ ...timeOffForm, reason: e.target.value })}
                  placeholder="Any additional details..."
                  rows={2}
                  className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)] resize-none"
                />
              </div>
            </div>
            <div className="px-6 py-4 border-t border-[var(--av-border)] flex justify-end gap-2">
              <button onClick={() => setShowTimeOffModal(false)} className="px-4 py-2 rounded-lg border border-[var(--av-border)]">
                Cancel
              </button>
              <button onClick={handleRequestTimeOff} disabled={saving} className="px-4 py-2 rounded-lg avenize-gradient text-white font-medium disabled:opacity-50">
                {saving ? 'Submitting...' : 'Submit Request'}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
    </EntitlementGate>
  )
}
