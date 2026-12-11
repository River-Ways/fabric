import { formatTime as formatTimeLib } from '../lib/format'
import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { CheckCircle2, Clock3, LocateFixed, LogIn, LogOut, RefreshCw, ShieldCheck, WifiOff, Settings2 } from 'lucide-react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useToast } from './Toast'
import { withPresenceQueueSyncLock, enqueuePresenceAction, getPresenceQueue, getPresenceQueueState, presenceNetworkState, removePresenceAction } from '../lib/presenceQueue'
import { businessDateKey } from '../lib/businessTimezone'
import { useAttendanceTimezone } from '../lib/useAttendanceTimezone'
import { resolveAttendanceDisplay, type AttendanceSessionRow } from '../lib/attendanceSession'
import { MotionButton } from './OrganismMotion'

type AttendanceRecord = {
  id: string
  date: string
  check_in_at: string | null
  check_out_at: string | null
  work_hours: number | null
  verification_status: string
}

function formatTime(value: string | null) {
  return value ? formatTimeLib(value) : '—'
}

type WorkTimerSettings = { format: 'clock' | 'words'; reminderAfterHours: number; browserReminders: boolean }
const TIMER_SETTINGS_KEY = 'avenize.workTimerSettings.v1'
const DEFAULT_TIMER_SETTINGS: WorkTimerSettings = { format: 'clock', reminderAfterHours: 8, browserReminders: false }

function readTimerSettings(): WorkTimerSettings {
  try {
    const raw = window.localStorage.getItem(TIMER_SETTINGS_KEY)
    if (!raw) return DEFAULT_TIMER_SETTINGS
    const parsed = JSON.parse(raw) as Partial<WorkTimerSettings>
    return { format: parsed.format === 'words' ? 'words' : 'clock', reminderAfterHours: [4, 6, 8, 10, 12].includes(Number(parsed.reminderAfterHours)) ? Number(parsed.reminderAfterHours) : 8, browserReminders: parsed.browserReminders === true }
  } catch { return DEFAULT_TIMER_SETTINGS }
}

function elapsedLabel(start: string, now: number, format: WorkTimerSettings['format'] = 'clock') {
  const seconds = Math.max(0, Math.floor((now - new Date(start).getTime()) / 1000))
  const hours = Math.floor(seconds / 3600)
  const minutes = Math.floor((seconds % 3600) / 60)
  const secs = seconds % 60
  if (format === 'words') return hours + 'h ' + String(minutes).padStart(2, '0') + 'm ' + String(secs).padStart(2, '0') + 's'
  return String(hours).padStart(2, '0') + ':' + String(minutes).padStart(2, '0') + ':' + String(secs).padStart(2, '0')
}

async function getPosition() {
  if (!navigator.geolocation) return null
  return new Promise<GeolocationPosition>((resolve, reject) => navigator.geolocation.getCurrentPosition(resolve, reject, { enableHighAccuracy: true, timeout: 10000, maximumAge: 30000 }))
}

export default function AttendanceQuickAction({ staffId }: { staffId: string }) {
  const { showToast } = useToast()
  const { staff } = useAuth()
  const timezone = useAttendanceTimezone(staff?.business_id)
  const [today, setToday] = useState<AttendanceRecord | null>(null)
  const [openSession, setOpenSession] = useState<AttendanceRecord | null>(null)
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState(false)
  const [busy, setBusy] = useState(false)
  const [now, setNow] = useState(Date.now())
  const [online, setOnline] = useState(typeof navigator === 'undefined' ? true : navigator.onLine)
  const [queued, setQueued] = useState(0)
  const [timerSettings, setTimerSettings] = useState<WorkTimerSettings>(() => readTimerSettings())
  const [settingsOpen, setSettingsOpen] = useState(false)
  const recoveredSessionRef = useRef<string | null>(null)
  const reminderSentRef = useRef<string | null>(null)

  const saveTimerSettings = (next: WorkTimerSettings) => {
    setTimerSettings(next)
    try {
      window.localStorage.setItem(TIMER_SETTINGS_KEY, JSON.stringify(next))
    } catch (error) {
      console.error('attendance.timer-settings.persist', error)
      showToast('Timer settings could not be saved in this browser. The change will apply until you leave this page.', 'error')
    }
  }

  const load = useCallback(async () => {
    if (!staffId) {
      setToday(null)
      setOpenSession(null)
      setLoadError(true)
      setLoading(false)
      return
    }
    setLoading(true)
    setLoadError(false)
    try {
      const { data, error } = await supabase
        .from('attendance_records')
        .select('id,date,check_in_at,check_out_at,work_hours,verification_status')
        .eq('staff_id', staffId)
        .eq('date', businessDateKey(new Date(), timezone))
        .order('check_in_at', { ascending: false, nullsFirst: false })
        .limit(1)
        .maybeSingle()
      if (error) throw error
      setToday((data as AttendanceRecord | null) ?? null)

      // Also fetch the OPEN session. After midnight an overnight shift's row is
      // still dated to the previous day, so reading today's row alone would
      // hide an in-progress session and offer a duplicate check-in.
      const { data: open, error: openError } = await supabase
        .from('attendance_records')
        .select('id,date,check_in_at,check_out_at,work_hours,verification_status')
        .eq('staff_id', staffId)
        .not('check_in_at', 'is', null)
        .is('check_out_at', null)
        .order('date', { ascending: false })
        .limit(1)
        .maybeSingle()
      if (openError) throw openError
      setOpenSession((open as AttendanceRecord | null) ?? null)
    } catch (error) {
      // If the session state is unknown, never leave stale actions enabled.
      setToday(null)
      setOpenSession(null)
      setLoadError(true)
      console.error('attendance.quick.load', error)
    } finally {
      setLoading(false)
    }
  }, [staffId, timezone])

  const syncQueue = useCallback(() => withPresenceQueueSyncLock(async () => {
    if (!navigator.onLine) return
    const queueState = getPresenceQueueState()
    if (!queueState.available) { setQueued(0); showToast(queueState.error || 'Saved offline attendance events cannot be read. Existing data has been preserved.', 'error'); return }
    const items = queueState.actions.filter(item => item.kind === 'clock_in' || item.kind === 'clock_out')
    setQueued(queueState.actions.length)
    for (const item of items) {
      try {
        const { error } = await supabase.rpc(item.kind === 'clock_in' ? 'clock_in_staff' : 'clock_out_staff', item.payload)
        if (error) throw error
        if (!removePresenceAction(item.id)) throw new Error('The server confirmed the event, but this browser could not update its saved queue. It remains stored locally.')
      } catch (error) {
        // Keep unconfirmed events queued; an RPC error can be transient or ambiguous.
        console.error('attendance.quick.sync', error)
        showToast('A queued attendance event could not be confirmed and remains queued. Open Attendance to review its status before retrying.', 'error')
        break
      }
    }
    const remaining = getPresenceQueueState()
    setQueued(remaining.available ? remaining.actions.length : 0)
    if (!remaining.available) { showToast(remaining.error || 'Saved offline attendance events could not be re-read. Existing data has been preserved.', 'error'); return }
    await load()
  }), [load, showToast])

  useEffect(() => { if (navigator.onLine) void syncQueue(); else void load() }, [load, syncQueue])

  useEffect(() => {
    const timer = window.setInterval(() => setNow(Date.now()), 1000)
    return () => window.clearInterval(timer)
  }, [])

  useEffect(() => {
    const onOnline = () => { setOnline(true); void syncQueue() }
    const onOffline = () => setOnline(false)
    window.addEventListener('online', onOnline)
    window.addEventListener('offline', onOffline)
    const queueState = getPresenceQueueState()
    setQueued(queueState.available ? queueState.actions.length : 0)
    if (!queueState.available) showToast(queueState.error || 'Saved offline attendance events could not be read. Existing data has been preserved.', 'error')
    return () => { window.removeEventListener('online', onOnline); window.removeEventListener('offline', onOffline) }
  }, [load, syncQueue])

  const todayKey = businessDateKey(new Date(), timezone)
  const display = useMemo(
    () => resolveAttendanceDisplay(
      today as AttendanceSessionRow | null,
      openSession as AttendanceSessionRow | null,
      todayKey,
    ),
    [today, openSession, todayKey],
  )
  const active = display.active
  const checkedIn = display.canCheckOut
  const completed = display.state === 'completed'
  const stale = display.stale
  const recoverStale = async () => {
    setBusy(true)
    try {
      const { data, error } = await supabase.rpc('resolve_stale_attendance_session', { p_client_event_id: crypto.randomUUID() })
      if (error) throw error
      showToast(`Stale work session closed at the ${Number(data?.work_hours || 24).toFixed(2)}h maximum.`, 'success')
      await load()
    } catch (error: any) {
      const message = String(error?.message || '')
      showToast(message.includes('SESSION_NOT_STALE') ? 'This session is no longer stale. Refreshing its current state.' : message.includes('NOT_CLOCKED_IN') ? 'There is no open work session to recover.' : 'The stale work session could not be recovered. Try again.', 'error')
      await load()
    } finally {
      setBusy(false)
    }
  }
  const elapsed = useMemo(
    () => (active?.check_in_at && checkedIn ? elapsedLabel(active.check_in_at, now, timerSettings.format) : null),
    [active?.check_in_at, checkedIn, now, timerSettings.format],
  )

  // Automatically repair stale sessions once identified; the server caps time at the maximum.
  useEffect(() => {
    if (!stale || !active?.id || loading || loadError || busy || recoveredSessionRef.current === active.id) return
    recoveredSessionRef.current = active.id
    void recoverStale()
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [stale, active?.id, loading, loadError, busy])

  useEffect(() => {
    if (!checkedIn || !active?.id || !active.check_in_at || !timerSettings.browserReminders) return
    const elapsedHours = (now - new Date(active.check_in_at).getTime()) / 3600000
    if (elapsedHours < timerSettings.reminderAfterHours || reminderSentRef.current === active.id) return
    reminderSentRef.current = active.id
    if ('Notification' in window && Notification.permission === 'granted') {
      try {
        new Notification('Avenize work timer reminder', { body: 'Your work session has been running for ' + timerSettings.reminderAfterHours + ' hours. Check your attendance when convenient.' })
      } catch (error) {
        console.warn('attendance.notifications.display', error)
        showToast('Your work timer is still running, but this browser could not display the reminder.', 'info')
      }
    }
  }, [active?.id, active?.check_in_at, checkedIn, now, timerSettings.browserReminders, timerSettings.reminderAfterHours])

  const perform = async (kind: 'clock_in' | 'clock_out') => {
    setBusy(true)
    const clientEventId = crypto.randomUUID()
    let position: GeolocationPosition | null = null
    try { position = await getPosition() } catch { /* Server policy decides whether location is required. */ }
    const payload = {
      p_lat: position?.coords.latitude ?? null,
      p_lng: position?.coords.longitude ?? null,
      p_accuracy_meters: position?.coords.accuracy ?? null,
      p_device: navigator.userAgent.slice(0, 240),
      p_network_state: presenceNetworkState(),
      p_client_event_id: clientEventId,
    }

    if (!navigator.onLine) {
      const queuedAction = enqueuePresenceAction({ kind, payload, id: clientEventId })
      if (queuedAction) {
        setQueued(getPresenceQueue().length)
        showToast(`${kind === 'clock_in' ? 'Check-in' : 'Check-out'} saved offline. It will sync when you reconnect.`, 'success')
      } else {
        showToast('This browser could not save the action offline. Reconnect before trying again.', 'error')
      }
      setBusy(false)
      return
    }

    try {
      const { data, error } = await supabase.rpc(kind === 'clock_in' ? 'clock_in_staff' : 'clock_out_staff', payload)
      if (error) throw error
      showToast(data?.verification_status === 'verified' ? 'Work session recorded and location verified.' : 'Work session recorded.', 'success')
      await load()
    } catch (error: any) {
      const message = String(error?.message || '')
      if (!navigator.onLine || /fetch|network|Failed to/i.test(message)) {
        const queuedAction = enqueuePresenceAction({ kind, payload, id: clientEventId })
        if (queuedAction) {
          setQueued(getPresenceQueue().length)
          showToast('Network interrupted. The event is safely queued and will retry.', 'info')
        } else {
          showToast('Network interrupted and this browser could not save the event. Reconnect before retrying.', 'error')
        }
      } else {
        if (message.includes('STALE_SESSION')) {
          showToast('This session exceeded the 24-hour maximum. Resolve the stale session to stop the timer.', 'error')
          await load()
        } else {
          showToast(message.includes('OUTSIDE_GEOFENCE') ? 'You are outside the allowed work location.' : message.includes('LOCATION_REQUIRED') ? 'Location is required for this business. Enable location and try again.' : message.includes('NOT_CLOCKED_IN') ? 'There is no active work session to check out.' : 'The attendance action could not be completed.', 'error')
        }
      }
    } finally {
      setBusy(false)
    }
  }

  if (loading) return <div className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4"><div className="flex items-center gap-3 text-sm text-[var(--av-text-muted)]"><RefreshCw size={16} className="animate-spin" /> Checking today’s work session…</div></div>
  if (loadError) return (
    <div role="alert" className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4">
      <p className="text-sm text-[var(--av-text)]">We couldn’t confirm your current work session, so clock actions are paused.</p>
      <button type="button" onClick={() => void load()} className="mt-3 min-h-11 rounded-xl border border-[var(--av-border)] px-4 text-sm font-semibold text-[var(--av-text)]">Retry</button>
    </div>
  )

  return (
    <section className={`attendance-quick-action rounded-2xl border p-4 sm:p-5 ${checkedIn ? 'border-[var(--av-success)]/30 bg-[var(--av-success-soft)]' : completed ? 'border-[var(--av-border)] bg-[var(--av-surface)]' : 'border-[var(--av-border)] bg-[var(--av-surface)]'}`} aria-label="Work session">
      <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
        <div className="min-w-0">
          <div className="flex items-center gap-2 text-[11px] font-semibold uppercase tracking-[0.12em] text-[var(--av-text-muted)]"><Clock3 size={14} aria-hidden="true" /> Work session {checkedIn ? '· Active' : completed ? '· Completed' : ''}</div>
          <div className="mt-1 flex flex-wrap items-baseline gap-x-3 gap-y-1">
            {checkedIn ? <><span className="text-2xl font-bold tabular-nums tracking-tight text-[var(--av-text)]" aria-label={"Elapsed work time " + elapsed}>{elapsed}</span><span className="text-xs text-[var(--av-text-muted)]">elapsed</span></> : completed ? <><span className="text-xl font-bold text-[var(--av-text)]">{Number(today?.work_hours || 0).toFixed(2)}h</span><span className="text-xs text-[var(--av-text-muted)]">worked today</span></> : <span className="text-base font-semibold text-[var(--av-text)]">Your workday has not started</span>}
          </div>
          <div className="mt-2 flex flex-wrap items-center gap-x-3 gap-y-1 text-xs text-[var(--av-text-muted)]">
            {active?.check_in_at && <span>In {formatTime(active.check_in_at)}</span>}
            {active?.check_out_at && <span>Out {formatTime(active.check_out_at)}</span>}
            {display.overnight && <span className="font-medium text-[var(--av-text)]">Shift started {active?.date} — still open</span>}
            {!online && <span className="inline-flex items-center gap-1"><WifiOff size={12} /> Offline</span>}
            {queued > 0 && <span>{queued} pending sync</span>}
          </div>
        </div>

        <div className="flex w-full shrink-0 flex-col gap-2 sm:w-auto sm:min-w-[190px]">
          {display.canCheckIn && <MotionButton onClick={() => void perform('clock_in')} disabled={busy} className="inline-flex min-h-11 w-full items-center justify-center gap-2 rounded-xl bg-[var(--av-primary)] px-5 font-semibold text-white shadow-sm hover:bg-[var(--av-primary-hover)] disabled:opacity-50"><LogIn size={17} /> {busy ? 'Starting…' : 'Check in & start work'}</MotionButton>}
          {stale && <MotionButton onClick={() => void recoverStale()} disabled={busy} className="inline-flex min-h-11 w-full items-center justify-center gap-2 rounded-xl bg-[var(--av-warning)] px-5 font-semibold text-white shadow-sm hover:opacity-90 disabled:opacity-50"><LogOut size={17} /> {busy ? 'Resolving…' : 'Resolve stale session'}</MotionButton>}
          {!stale && checkedIn && <MotionButton onClick={() => void perform('clock_out')} disabled={busy} className="inline-flex min-h-11 w-full items-center justify-center gap-2 rounded-xl bg-[var(--av-primary)] px-5 font-semibold text-white shadow-sm hover:bg-[var(--av-primary-hover)] disabled:opacity-50"><LogOut size={17} /> {busy ? 'Closing…' : display.overnight ? 'Check out & finish overnight shift' : 'Check out & finish'}</MotionButton>}
          {completed && <div className="inline-flex min-h-11 w-full items-center justify-center gap-2 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] px-4 text-sm font-semibold text-[var(--av-text)]"><CheckCircle2 size={17} className="text-[var(--av-success)]" /> Workday complete</div>}
        </div>
      </div>
      <div className="mt-3 flex flex-wrap items-center justify-between gap-2">
        {display.canCheckIn && <p className="flex items-center gap-2 text-xs text-[var(--av-text-muted)]"><LocateFixed size={13} /> Check in here before you start. Avenize records the session against today’s attendance record.</p>}
        <button type="button" onClick={() => setSettingsOpen(value => !value)} aria-expanded={settingsOpen} className="inline-flex min-h-9 items-center gap-2 rounded-lg border border-[var(--av-border)] px-3 text-xs font-semibold text-[var(--av-text)] hover:bg-[var(--av-surface-elevated)]"><Settings2 size={14} /> Timer settings</button>
      </div>
      {settingsOpen && <div className="mt-3 grid gap-4 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-4 sm:grid-cols-2">
        <label className="grid gap-1.5 text-sm font-medium text-[var(--av-text)]">Timer display
          <select value={timerSettings.format} onChange={event => saveTimerSettings({ ...timerSettings, format: event.target.value === 'words' ? 'words' : 'clock' })} className="min-h-10 rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-3 text-sm">
            <option value="clock">HH:MM:SS (elapsed time)</option><option value="words">Hours, minutes and seconds</option>
          </select>
        </label>
        <label className="grid gap-1.5 text-sm font-medium text-[var(--av-text)]">Long-session reminder
          <select value={timerSettings.reminderAfterHours} onChange={event => saveTimerSettings({ ...timerSettings, reminderAfterHours: Number(event.target.value) })} className="min-h-10 rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-3 text-sm">
            <option value={4}>After 4 hours</option><option value={6}>After 6 hours</option><option value={8}>After 8 hours</option><option value={10}>After 10 hours</option><option value={12}>After 12 hours</option>
          </select>
        </label>
        <div className="sm:col-span-2 flex items-start justify-between gap-4">
          <div><p className="text-sm font-medium text-[var(--av-text)]">Browser notification</p><p className="mt-1 text-xs text-[var(--av-text-muted)]">Remind once per work session when the selected duration is reached. Requires browser notification permission.</p></div>
          <input aria-label="Enable browser timer reminders" type="checkbox" checked={timerSettings.browserReminders} onChange={async event => {
            const enabled = event.target.checked
            if (enabled && 'Notification' in window && Notification.permission === 'default') {
              try {
                const permission = await Notification.requestPermission()
                saveTimerSettings({ ...timerSettings, browserReminders: permission === 'granted' })
                if (permission !== 'granted') showToast('Browser notifications were not enabled. You can still use the in-app work timer.', 'info')
              } catch (error) {
                console.error('attendance.notifications.permission', error)
                saveTimerSettings({ ...timerSettings, browserReminders: false })
                showToast('Notification permission could not be requested. Your attendance timer will continue to work in the app.', 'error')
              }
            } else {
              const supported = 'Notification' in window
              const granted = supported && Notification.permission === 'granted'
              saveTimerSettings({ ...timerSettings, browserReminders: enabled && granted })
              if (enabled && !granted) showToast(supported ? 'Allow notifications in your browser settings to enable reminders.' : 'This browser does not support notifications. Your in-app timer remains available.', 'info')
            }
          }} className="mt-1 h-4 w-4 accent-[var(--av-primary)]" />
        </div>
        <p className="sm:col-span-2 text-xs text-[var(--av-text-muted)]">These display preferences are saved in this browser. Attendance times and the 24-hour maximum remain controlled by Avenize’s server.</p>
      </div>}
      {stale && <p className="mt-3 flex items-center gap-2 text-xs text-[var(--av-warning)]"><ShieldCheck size={13} /> This session exceeded the 24-hour maximum. Resolve it to stop the timer; Avenize records no more than 24 hours.</p>}
      {!stale && checkedIn && <p className="mt-3 flex items-center gap-2 text-xs text-[var(--av-text-muted)]"><ShieldCheck size={13} /> Session is open{display.overnight ? ' from the previous day — it will close against the correct shift' : ''}. The timer updates continuously until you check out.</p>}
    </section>
  )
}
