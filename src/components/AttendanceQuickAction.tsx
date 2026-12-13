import { formatTime as formatTimeLib } from '../lib/format'
import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { CheckCircle2, Clock3, LocateFixed, LogIn, LogOut, RefreshCw, ShieldCheck, WifiOff, Settings2 } from 'lucide-react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useToast } from './Toast'
import { enqueuePresenceAction, getPresenceQueue, presenceNetworkState, removePresenceAction } from '../lib/presenceQueue'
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

function readTimerSettings(key = TIMER_SETTINGS_KEY): WorkTimerSettings {
  try {
    const raw = window.localStorage.getItem(key)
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
  const { staff, session } = useAuth()
  const timezone = useAttendanceTimezone(staff?.business_id)
  const [today, setToday] = useState<AttendanceRecord | null>(null)
  const [openSession, setOpenSession] = useState<AttendanceRecord | null>(null)
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState(false)
  const [busy, setBusy] = useState(false)
  const [now, setNow] = useState(Date.now())
  const [online, setOnline] = useState(typeof navigator === 'undefined' ? true : navigator.onLine)
  const [queued, setQueued] = useState(0)
  const timerSettingsKey = session?.user?.id ? `${TIMER_SETTINGS_KEY}.${session.user.id}` : `${TIMER_SETTINGS_KEY}.anonymous`
  const [timerSettings, setTimerSettings] = useState<WorkTimerSettings>(() => readTimerSettings(timerSettingsKey))
  const [settingsOpen, setSettingsOpen] = useState(false)
  const recoveredSessionRef = useRef<string | null>(null)
  const reminderSentRef = useRef<string | null>(null)
  const loadRequestRef = useRef(0)
  const userId = session?.user?.id || ''
  const businessId = staff?.business_id
  const activeScopeRef = useRef({ userId, staffId: staff?.id, businessId })
  activeScopeRef.current = { userId, staffId: staff?.id, businessId }

  const saveTimerSettings = (next: WorkTimerSettings) => {
    setTimerSettings(next)
    try {
      window.localStorage.setItem(timerSettingsKey, JSON.stringify(next))
    } catch (error) {
      // Keep the in-view setting active, but tell the user it will not persist.
      console.warn('attendance.timer-settings.save', error)
      showToast('Timer settings could not be saved in this browser. They remain active until you close this session.', 'error')
    }
  }

  const load = useCallback(async () => {
    const requestId = ++loadRequestRef.current
    if (!session || !userId || !businessId || !staff?.id || staffId !== staff.id) {
      setToday(null); setOpenSession(null); setLoadError(true); setLoading(false)
      return
    }
    setLoading(true)
    setLoadError(false)
    setToday(null)
    setOpenSession(null)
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
      if (requestId !== loadRequestRef.current) return
      setToday((data as AttendanceRecord | null) ?? null)

      // Also fetch the OPEN session so overnight shifts remain visible.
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
      if (requestId !== loadRequestRef.current) return
      setOpenSession((open as AttendanceRecord | null) ?? null)
    } catch (error) {
      if (requestId === loadRequestRef.current) {
        setToday(null); setOpenSession(null); setLoadError(true)
        console.error('attendance.quick.load', error)
      }
    } finally {
      if (requestId === loadRequestRef.current) setLoading(false)
    }
  }, [businessId, session, staff?.id, staffId, timezone, userId])

  useEffect(() => { void load() }, [load])

  useEffect(() => { setTimerSettings(readTimerSettings(timerSettingsKey)) }, [timerSettingsKey])

  useEffect(() => {
    const timer = window.setInterval(() => setNow(Date.now()), 1000)
    return () => window.clearInterval(timer)
  }, [])

  useEffect(() => {
    const onOnline = () => { setOnline(true); void load() }
    const onOffline = () => setOnline(false)
    window.addEventListener('online', onOnline)
    window.addEventListener('offline', onOffline)
    setQueued(getPresenceQueue(userId).length)
    return () => { window.removeEventListener('online', onOnline); window.removeEventListener('offline', onOffline) }
  }, [load, userId])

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
    if (!session || !userId || !businessId || !staff?.id || staffId !== staff.id) return
    const actionScope = { userId, staffId: staff.id, businessId }
    setBusy(true)
    try {
      const { data, error } = await supabase.rpc('resolve_stale_attendance_session', { p_client_event_id: crypto.randomUUID() })
      if (error) throw error
      if (activeScopeRef.current.userId !== actionScope.userId || activeScopeRef.current.staffId !== actionScope.staffId || activeScopeRef.current.businessId !== actionScope.businessId) return
      showToast(`Stale work session closed at the ${Number(data?.work_hours || 24).toFixed(2)}h maximum.`, 'success')
      await load()
    } catch (error: any) {
      if (activeScopeRef.current.userId !== actionScope.userId || activeScopeRef.current.staffId !== actionScope.staffId || activeScopeRef.current.businessId !== actionScope.businessId) return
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
      new Notification('Avenize work timer reminder', { body: 'Your work session has been running for ' + timerSettings.reminderAfterHours + ' hours. Check your attendance when convenient.' })
    }
  }, [active?.id, active?.check_in_at, checkedIn, now, timerSettings.browserReminders, timerSettings.reminderAfterHours])

  const perform = async (kind: 'clock_in' | 'clock_out') => {
    if (!session || !userId || !businessId || !staff?.id || staffId !== staff.id) return
    const actionScope = { userId, staffId: staff.id, businessId }
    setBusy(true)
    const clientEventId = crypto.randomUUID()
    let position: GeolocationPosition | null = null
    try { position = await getPosition() } catch { /* Server policy decides whether location is required. */ }
    if (activeScopeRef.current.userId !== actionScope.userId || activeScopeRef.current.staffId !== actionScope.staffId || activeScopeRef.current.businessId !== actionScope.businessId) { setBusy(false); return }
    const payload = {
      p_lat: position?.coords.latitude ?? null,
      p_lng: position?.coords.longitude ?? null,
      p_accuracy_meters: position?.coords.accuracy ?? null,
      p_device: navigator.userAgent.slice(0, 240),
      p_network_state: presenceNetworkState(),
      p_client_event_id: clientEventId,
    }

    if (!navigator.onLine) {
      try {
        enqueuePresenceAction(userId, { kind, payload, id: clientEventId })
        setQueued(getPresenceQueue(userId).length)
        showToast(kind === 'clock_in' ? 'Check-in saved offline. It will sync when you reconnect.' : 'Check-out saved offline. It will sync when you reconnect.', 'success')
      } catch {
        showToast('Offline storage is unavailable. This attendance event was not saved; reconnect before retrying.', 'error')
      }
      setBusy(false)
      return
    }

    try {
      const { data, error } = await supabase.rpc(kind === 'clock_in' ? 'clock_in_staff' : 'clock_out_staff', payload)
      if (error) throw error
      if (activeScopeRef.current.userId !== actionScope.userId || activeScopeRef.current.staffId !== actionScope.staffId || activeScopeRef.current.businessId !== actionScope.businessId) return
      showToast(data?.verification_status === 'verified' ? 'Work session recorded and location verified.' : 'Work session recorded.', 'success')
      await load()
    } catch (error: any) {
      if (activeScopeRef.current.userId !== actionScope.userId || activeScopeRef.current.staffId !== actionScope.staffId || activeScopeRef.current.businessId !== actionScope.businessId) return
      const message = String(error?.message || '')
      if (!navigator.onLine || /fetch|network|Failed to/i.test(message)) {
        try {
          enqueuePresenceAction(userId, { kind, payload, id: clientEventId })
          setQueued(getPresenceQueue(userId).length)
          showToast('Network interrupted. The event is safely queued and will retry.', 'info')
        } catch {
          showToast('Network interrupted and offline storage is unavailable. This event was not queued; verify attendance before retrying.', 'error')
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
              const permission = await Notification.requestPermission()
              saveTimerSettings({ ...timerSettings, browserReminders: permission === 'granted' })
            } else saveTimerSettings({ ...timerSettings, browserReminders: enabled && 'Notification' in window && Notification.permission === 'granted' })
          }} className="mt-1 h-4 w-4 accent-[var(--av-primary)]" />
        </div>
        <p className="sm:col-span-2 text-xs text-[var(--av-text-muted)]">These display preferences are saved in this browser. Attendance times and the 24-hour maximum remain controlled by Avenize’s server.</p>
      </div>}
      {stale && <p className="mt-3 flex items-center gap-2 text-xs text-[var(--av-warning)]"><ShieldCheck size={13} /> This session exceeded the 24-hour maximum. Resolve it to stop the timer; Avenize records no more than 24 hours.</p>}
      {!stale && checkedIn && <p className="mt-3 flex items-center gap-2 text-xs text-[var(--av-text-muted)]"><ShieldCheck size={13} /> Session is open{display.overnight ? ' from the previous day — it will close against the correct shift' : ''}. The timer updates continuously until you check out.</p>}
    </section>
  )
}
