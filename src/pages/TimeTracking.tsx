import { formatDate, formatTime } from '../lib/format'
import { useState, useEffect, useRef } from 'react'
import { Link } from 'react-router-dom'
import { supabase } from '../lib/supabase'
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

const toDateKey = (date: Date) => {
  const year = date.getUTCFullYear()
  const month = String(date.getUTCMonth() + 1).padStart(2, '0')
  const day = String(date.getUTCDate()).padStart(2, '0')
  return year + '-' + month + '-' + day
}

const dateFromKey = (key: string) => {
  const [year, month, day] = key.split('-').map(Number)
  return new Date(Date.UTC(year, month - 1, day, 12))
}

const dateKeyInTimezone = (date: Date, timeZone: string) => {
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone, year: 'numeric', month: '2-digit', day: '2-digit',
  }).formatToParts(date)
  const values = Object.fromEntries(parts.map(part => [part.type, part.value]))
  return values.year + '-' + values.month + '-' + values.day
}

const localDateTimeToUtc = (dateKey: string, time: string, timeZone: string) => {
  const [year, month, day] = dateKey.split('-').map(Number)
  const [hour, minute] = time.split(':').map(Number)
  const targetUtc = Date.UTC(year, month - 1, day, hour, minute)
  let candidate = targetUtc

  // Resolve business-local wall time without relying on the browser timezone.
  for (let attempt = 0; attempt < 3; attempt += 1) {
    const parts = new Intl.DateTimeFormat('en-CA', {
      timeZone, year: 'numeric', month: '2-digit', day: '2-digit',
      hour: '2-digit', minute: '2-digit', hourCycle: 'h23',
    }).formatToParts(new Date(candidate))
    const values = Object.fromEntries(parts.map(part => [part.type, part.value]))
    const representedUtc = Date.UTC(
      Number(values.year), Number(values.month) - 1, Number(values.day),
      Number(values.hour), Number(values.minute),
    )
    candidate += targetUtc - representedUtc
  }

  return new Date(candidate).toISOString()
}

const getWeekStartForTimezone = (timeZone: string) => {
  const date = dateFromKey(dateKeyInTimezone(new Date(), timeZone))
  const daysSinceMonday = (date.getUTCDay() + 6) % 7
  date.setUTCDate(date.getUTCDate() - daysSinceMonday)
  return date
}

const getWeekEnd = (weekStart: Date) => {
  const end = new Date(weekStart)
  end.setUTCDate(end.getUTCDate() + 6)
  return end
}

const shiftWeek = (weekStart: Date, offset: number) => {
  const next = new Date(weekStart)
  next.setUTCDate(next.getUTCDate() + offset * 7)
  return next
}

const formatBusinessDate = (date: Date, options: Intl.DateTimeFormatOptions) =>
  new Intl.DateTimeFormat(undefined, { ...options, timeZone: 'UTC' }).format(date)

const WEEKDAYS = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
const LEAVE_TYPES = [
  { value: 'vacation', label: 'Vacation', icon: Plane, color: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]' },
  { value: 'sick', label: 'Sick Leave', icon: Heart, color: 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]' },
  { value: 'personal', label: 'Personal', icon: User, color: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]' },
  { value: 'unpaid', label: 'Unpaid', icon: Clock, color: 'bg-[var(--av-surface-elevated)] text-[var(--av-text)]' },
]

export default function TimeTracking() {
  const { businessId, activeStaffId, loading: workspaceStaffLoading, error: workspaceStaffError } = useActiveWorkspaceStaff()
  const { showToast } = useToast()
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [activeEntry, setActiveEntry] = useState<TimeEntry | null>(null)
  const [entries, setEntries] = useState<TimeEntry[]>([])
  const [summaries, setSummaries] = useState<DailySummary[]>([])
  const [timezoneLoaded, setTimezoneLoaded] = useState(false)
  const [businessTimezone, setBusinessTimezone] = useState('Africa/Lagos')
  const [weekStart, setWeekStart] = useState(getWeekStartForTimezone('Africa/Lagos'))
  const [showManualModal, setShowManualModal] = useState(false)
  const [showTimeOffModal, setShowTimeOffModal] = useState(false)
  const [elapsed, setElapsed] = useState(0)
  const [saving, setSaving] = useState(false)
  const [timesheet, setTimesheet] = useState<{
    id: string; status: string; total_minutes: number; billable_minutes: number;
  } | null>(null)
  const [submitting, setSubmitting] = useState(false)
  const loadSequence = useRef(0)

  // Manual entry form
  const [manualForm, setManualForm] = useState({
    description: '',
    date: toDateKey(new Date()),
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

  function formatElapsed(seconds: number): string {
    const h = Math.floor(seconds / 3600)
    const m = Math.floor((seconds % 3600) / 60)
    const s = seconds % 60
    return `${h.toString().padStart(2, '0')}:${m.toString().padStart(2, '0')}:${s.toString().padStart(2, '0')}`
  }

  async function loadData() {
    if (!timezoneLoaded) return
    const requestId = ++loadSequence.current
    if (!businessId || !activeStaffId) {
      setEntries([])
      setSummaries([])
      setTimesheet(null)
      setActiveEntry(null)
      setLoadError(workspaceStaffError ?? 'Choose a workspace with an active employee profile to view time records.')
      setLoading(false)
      return
    }
    setLoading(true)
    setLoadError(null)

    try {
      // Check for active entry
      const { data: active, error: activeError } = await supabase.from('time_entries').select('*').eq('business_id', businessId).eq('staff_id', activeStaffId).eq('status', 'active').order('start_time', { ascending: false }).limit(1).maybeSingle()
      if (activeError) throw activeError
      if (requestId !== loadSequence.current) return
      if (active) {
        setActiveEntry(active as TimeEntry)
        const start = new Date(active.start_time).getTime()
        setElapsed(Math.floor((Date.now() - start) / 1000))
      } else {
        setActiveEntry(null)
        setElapsed(0)
      }

      // Load entries for the week
      const startDate = toDateKey(weekStart)
      const endDate = toDateKey(getWeekEnd(weekStart))

      const startBoundary = localDateTimeToUtc(startDate, '00:00', businessTimezone)
      const endBoundary = localDateTimeToUtc(toDateKey(shiftWeek(weekStart, 1)), '00:00', businessTimezone)
      const { data: entriesData, error: entriesError } = await supabase
        .from('time_entries')
        .select('*, task:tasks(title), project:projects(name)')
        .eq('business_id', businessId).eq('staff_id', activeStaffId)
        .gte('start_time', startBoundary)
        .lt('start_time', endBoundary)
        .neq('status', 'discarded')
        .order('start_time', { ascending: false })
      if (entriesError) throw entriesError

      if (requestId !== loadSequence.current) return
      // Replace the week slice even when it is empty; otherwise changing
      // weeks can leave the previous week's entries visible as current data.
      setEntries((entriesData ?? []) as any[])

      // Load daily summaries
      const { data: summaryData, error: summaryError } = await supabase
        .from('daily_time_summaries')
        .select('*')
        .eq('business_id', businessId).eq('staff_id', activeStaffId)
        .gte('date', startDate)
        .lte('date', endDate)
        .order('date')
      if (summaryError) throw summaryError

      if (requestId !== loadSequence.current) return
      setSummaries((summaryData ?? []) as DailySummary[])

      // Load the week's timesheet (if any) so we can show its approval
      // status and gate editing once submitted/approved.
      const ws = toDateKey(weekStart)
      const { data: ts, error: timesheetError } = await supabase
        .from('timesheets')
        .select('id, status, total_minutes, billable_minutes')
        .eq('business_id', businessId).eq('staff_id', activeStaffId)
        .eq('week_start', ws)
        .maybeSingle()
      if (timesheetError) throw timesheetError
      if (requestId !== loadSequence.current) return
      setTimesheet(ts as any)
    } catch (error) {
      if (requestId !== loadSequence.current) return
      console.error('Time tracking data could not be loaded:', error)
      setLoadError('Time entries, daily summaries or timesheet status could not be loaded. Existing records have been preserved.')
    } finally {
      if (requestId === loadSequence.current) setLoading(false)
    }
  }

  useEffect(() => {
    let cancelled = false
    setTimezoneLoaded(false)
    setLoading(true)
    setLoadError(null)
    setEntries([])
    setSummaries([])
    setTimesheet(null)
    setActiveEntry(null)
    if (workspaceStaffLoading) {
      setLoading(true)
      return () => { cancelled = true }
    }
    if (!businessId || !activeStaffId) {
      setLoadError(workspaceStaffError ?? 'Choose an active business workspace with an employee profile to view time tracking.')
      setLoading(false)
      return () => { cancelled = true }
    }
    void (async () => {
      const { data, error } = await supabase
        .from('businesses')
        .select('timezone')
        .eq('id', businessId)
        .maybeSingle()
      if (cancelled) return
      if (error) {
        setLoadError('Business timezone could not be loaded. Time tracking submission is paused.')
        setLoading(false)
        return
      }
      const timezone = data?.timezone || 'Africa/Lagos'
      setBusinessTimezone(timezone)
      setWeekStart(getWeekStartForTimezone(timezone))
      setManualForm(current => ({ ...current, date: dateKeyInTimezone(new Date(), timezone) }))
      setTimezoneLoaded(true)
    })()
    return () => { cancelled = true }
  }, [businessId, activeStaffId, workspaceStaffLoading, workspaceStaffError])

  useEffect(() => {
    if (!timezoneLoaded) return
    void loadData()
    return () => { loadSequence.current += 1 }
  }, [activeStaffId, businessId, weekStart, timezoneLoaded])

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
    if (!businessId || !activeStaffId) {
      showToast('Choose a workspace before starting a timer.', 'error')
      return
    }
    setSaving(true)
    const { error } = await supabase.rpc('start_time_tracking', {
      p_business_id: businessId,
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
    if (!businessId || !activeStaffId) {
      showToast('Choose a workspace before stopping a timer.', 'error')
      return
    }
    setSaving(true)
    const { error } = await supabase.rpc('stop_time_tracking', { p_business_id: businessId })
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
    if (!businessId || !activeStaffId) {
      showToast('Choose a workspace before adding a time entry.', 'error')
      return
    }
    setSaving(true)
    const startTime = localDateTimeToUtc(manualForm.date, manualForm.startTime, businessTimezone)
    const endTime = localDateTimeToUtc(manualForm.date, manualForm.endTime, businessTimezone)
    if (new Date(endTime).getTime() <= new Date(startTime).getTime()) {
      showToast('End time must be after start time', 'error')
      setSaving(false)
      return
    }

    const { error } = await supabase.rpc('add_manual_time_entry', {
      p_business_id: businessId,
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
    if (!businessId || !activeStaffId) {
      showToast('Choose an active workspace before requesting time off.', 'error')
      return
    }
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
      p_business_id: businessId,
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
    if (!activeStaffId || !businessId) return
    if (entries.length === 0) { showToast('No time to submit this week', 'error'); return }
    if (timesheet?.status === 'submitted') { showToast('Already submitted', 'error'); return }
    setSubmitting(true)
    try {
      const ws = toDateKey(weekStart)
      const we = toDateKey(getWeekEnd(weekStart))
      const { data, error } = await supabase.rpc('submit_timesheet_for_week', {
        p_business_id: businessId,
        p_week_start: ws,
        p_week_end: we,
      })
      if (error) throw error
      const result = Array.isArray(data) ? data[0] : data
      if (!result?.id || result.status !== 'submitted' || !result.approval_id) {
        throw new Error('The server did not confirm timesheet submission and approval creation.')
      }
      showToast('Week submitted for approval', 'success')
      loadData()
    } catch (e) {
      console.error('submitWeek failed', e)
      showToast(e instanceof Error ? e.message : 'Could not submit timesheet. Please retry.', 'error')
    } finally {
      setSubmitting(false)
    }
  }



  const weekDays = Array.from({ length: 7 }, (_, i) => {
    const date = new Date(weekStart)
    date.setUTCDate(date.getUTCDate() + i)
    const summary = summaries.find((s) => s.date === toDateKey(date))
    return { date, summary, isToday: toDateKey(date) === dateKeyInTimezone(new Date(), businessTimezone) }
  })

  const weekTotal = summaries.reduce((sum, s) => sum + s.total_minutes, 0)

  if (loading) return <EntitlementGate feature="time_tracking" modal={true}><AvenizeState kind="loading" title="Loading time records" description="Checking your active timer, weekly entries and timesheet." /></EntitlementGate>
  if (loadError) return <EntitlementGate feature="time_tracking" modal={true}><AvenizeState kind="error" title="Time records are unavailable" description={loadError} action={{ label: 'Try again', onClick: () => void loadData() }} /></EntitlementGate>

  return (
    <EntitlementGate feature="time_tracking" modal={true}>
    <div className="pb-20">
      <AvenizePageHeader title="Time Tracking" description="Track your work hours and request time off">
        <div className="flex gap-2">
          <button
            onClick={() => setShowManualModal(true)}
            className="flex items-center gap-2 px-3 py-2 rounded-lg border border-[var(--av-border)] text-sm"
          >
            <Plus size={14} />
            Manual
          </button>
          <button
            onClick={() => setShowTimeOffModal(true)}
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
                onClick={handleStop}
                disabled={saving}
                className="flex items-center gap-2 px-6 py-3 rounded-xl bg-[var(--av-danger-soft)]0 text-white font-medium disabled:opacity-50"
              >
                <Square size={18} />
                Stop
              </button>
            ) : (
              <button
                onClick={handleStart}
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
          onClick={() => setWeekStart(shiftWeek(weekStart, -1))}
          className="p-2 rounded-lg hover:bg-black/[0.05]"
        >
          <ChevronLeft size={20} />
        </button>
        <div className="flex items-center gap-3">
          <h2 className="font-medium">
            {formatBusinessDate(weekStart, { month: 'long', day: 'numeric' })} -{' '}
            {formatBusinessDate(getWeekEnd(weekStart), { month: 'long', day: 'numeric', year: 'numeric' })}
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
          onClick={() => setWeekStart(shiftWeek(weekStart, 1))}
          className="p-2 rounded-lg hover:bg-black/[0.05]"
        >
          <ChevronRight size={20} />
        </button>
      </div>

      {/* Submission is handled here; all decisions live in the audited Approvals queue. */}
      <div className="flex items-center justify-between gap-3 flex-wrap mb-4">
        {!timesheet || timesheet.status === 'draft' || timesheet.status === 'reopened' ? (
          <>
            <div>
              {timesheet?.status === 'reopened' && (
                <p className="text-sm text-[var(--av-warning)] mb-1">This timesheet was returned for correction. Review the decision note before resubmitting.</p>
              )}
              <p className="text-sm text-[var(--av-text-secondary)]">Submit your completed week for an authorized approver to review.</p>
            </div>
            <button
              onClick={submitWeek}
              disabled={submitting || entries.length === 0}
              className="flex items-center gap-2 px-4 py-2 bg-[var(--av-primary)] text-white rounded-xl text-sm font-medium hover:bg-[var(--av-primary-hover)] disabled:opacity-50 transition"
            >
              <Send size={16} />
              {submitting ? 'Submitting…' : 'Submit Week for Approval'}
            </button>
          </>
        ) : timesheet.status === 'submitted' ? (
          <div className="flex items-center justify-between gap-3 flex-wrap w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4">
            <div>
              <p className="text-sm font-semibold text-[var(--av-text)]">Week submitted for approval</p>
              <p className="text-xs text-[var(--av-text-secondary)] mt-1">Decision actions and their audit history are managed centrally in Approvals.</p>
            </div>
            <Link to="/app/approvals" className="inline-flex items-center gap-2 rounded-lg border border-[var(--av-border-strong)] px-3 py-2 text-sm font-medium text-[var(--av-text)] hover:bg-[var(--av-surface-hover)]">
              Open Approvals
            </Link>
          </div>
        ) : timesheet.status === 'approved' ? (
          <p role="status" className="w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4 text-sm text-[var(--av-text-secondary)]">This week’s timesheet has been approved.</p>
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
              {WEEKDAYS[(date.getUTCDay() + 6) % 7]}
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
