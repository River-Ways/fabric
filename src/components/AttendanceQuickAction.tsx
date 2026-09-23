import { useCallback, useEffect, useMemo, useState } from 'react'
import { CheckCircle2, Clock3, LocateFixed, LogIn, LogOut, RefreshCw, ShieldCheck, WifiOff } from 'lucide-react'
import { supabase } from '../lib/supabase'
import { useToast } from './Toast'
import { getPresenceQueue } from '../lib/presenceQueue'
import { localDayKey, performPresenceAction, presenceQueuedMessage, presenceSuccessMessage, readBusinessTimezone, type PresenceKind } from '../lib/presence'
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
  return value ? new Date(value).toLocaleTimeString('en-NG', { hour: '2-digit', minute: '2-digit' }) : '—'
}

function elapsedLabel(start: string, now: number) {
  const seconds = Math.max(0, Math.floor((now - new Date(start).getTime()) / 1000))
  const hours = Math.floor(seconds / 3600)
  const minutes = Math.floor((seconds % 3600) / 60)
  const secs = seconds % 60
  return `${hours}h ${String(minutes).padStart(2, '0')}m ${String(secs).padStart(2, '0')}s`
}

export default function AttendanceQuickAction({ staffId, businessId }: { staffId: string; businessId?: string | null }) {
  const { showToast } = useToast()
  const [today, setToday] = useState<AttendanceRecord | null>(null)
  const [loading, setLoading] = useState(true)
  const [busy, setBusy] = useState(false)
  const [now, setNow] = useState(Date.now())
  const [online, setOnline] = useState(typeof navigator === 'undefined' ? true : navigator.onLine)
  const [queued, setQueued] = useState(0)

  const load = useCallback(async () => {
    if (!staffId) return
    setLoading(true)
    try {
      const { data, error } = await supabase.from('attendance_records').select('id,date,check_in_at,check_out_at,work_hours,verification_status').eq('staff_id', staffId).eq('date', localDayKey((await readBusinessTimezone(businessId)).timeZone)).maybeSingle()
      if (error) throw error
      setToday((data as AttendanceRecord | null) ?? null)
    } catch (error) {
      console.error('attendance.quick.load', error)
    } finally {
      setLoading(false)
    }
  }, [staffId, businessId])

  useEffect(() => { void load() }, [load])

  useEffect(() => {
    const timer = window.setInterval(() => setNow(Date.now()), 1000)
    return () => window.clearInterval(timer)
  }, [])

  useEffect(() => {
    const onOnline = () => { setOnline(true); setQueued(getPresenceQueue().length); void load() }
    const onOffline = () => setOnline(false)
    window.addEventListener('online', onOnline)
    window.addEventListener('offline', onOffline)
    setQueued(getPresenceQueue().length)
    return () => { window.removeEventListener('online', onOnline); window.removeEventListener('offline', onOffline) }
  }, [load])

  const checkedIn = Boolean(today?.check_in_at && !today?.check_out_at)
  const completed = Boolean(today?.check_in_at && today?.check_out_at)
  const elapsed = useMemo(() => today?.check_in_at && checkedIn ? elapsedLabel(today.check_in_at, now) : null, [today?.check_in_at, checkedIn, now])

  const perform = async (kind: PresenceKind) => {
    setBusy(true)
    try {
      const outcome = await performPresenceAction(kind)
      if (!outcome.ok) { showToast(outcome.message, 'error'); return }
      if (outcome.queued) { setQueued(getPresenceQueue().length); showToast(presenceQueuedMessage(kind), 'info'); return }
      showToast(presenceSuccessMessage(kind, outcome.data), 'success')
      await load()
    } finally {
      setBusy(false)
    }
  }

  if (loading) return <div className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4"><div className="flex items-center gap-3 text-sm text-[var(--av-text-muted)]"><RefreshCw size={16} className="animate-spin" /> Checking today’s work session…</div></div>

  return (
    <section className={`attendance-quick-action rounded-2xl border p-4 sm:p-5 ${checkedIn ? 'border-[var(--av-success)]/30 bg-[var(--av-success-soft)]' : completed ? 'border-[var(--av-border)] bg-[var(--av-surface)]' : 'border-[var(--av-border)] bg-[var(--av-surface)]'}`} aria-label="Work session">
      <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
        <div className="min-w-0">
          <div className="flex items-center gap-2 text-[11px] font-semibold uppercase tracking-[0.12em] text-[var(--av-text-muted)]"><Clock3 size={14} aria-hidden="true" /> Work session {checkedIn ? '· Active' : completed ? '· Completed' : ''}</div>
          <div className="mt-1 flex flex-wrap items-baseline gap-x-3 gap-y-1">
            {checkedIn ? <><span className="text-2xl font-bold tabular-nums text-[var(--av-text)]">{elapsed}</span><span className="text-xs text-[var(--av-text-muted)]">elapsed</span></> : completed ? <><span className="text-xl font-bold text-[var(--av-text)]">{Number(today?.work_hours || 0).toFixed(2)}h</span><span className="text-xs text-[var(--av-text-muted)]">worked today</span></> : <span className="text-base font-semibold text-[var(--av-text)]">Your workday has not started</span>}
          </div>
          <div className="mt-2 flex flex-wrap items-center gap-x-3 gap-y-1 text-xs text-[var(--av-text-muted)]">
            {today?.check_in_at && <span>In {formatTime(today.check_in_at)}</span>}
            {today?.check_out_at && <span>Out {formatTime(today.check_out_at)}</span>}
            {!online && <span className="inline-flex items-center gap-1"><WifiOff size={12} /> Offline</span>}
            {queued > 0 && <span>{queued} pending sync</span>}
          </div>
        </div>

        <div className="flex w-full shrink-0 flex-col gap-2 sm:w-auto sm:min-w-[190px]">
          {!today?.check_in_at && <MotionButton onClick={() => void perform('clock_in')} disabled={busy} className="inline-flex min-h-11 w-full items-center justify-center gap-2 rounded-xl bg-black px-5 font-semibold text-white shadow-sm disabled:opacity-50"><LogIn size={17} /> {busy ? 'Starting…' : 'Check in & start work'}</MotionButton>}
          {checkedIn && <MotionButton onClick={() => void perform('clock_out')} disabled={busy} className="inline-flex min-h-11 w-full items-center justify-center gap-2 rounded-xl bg-black px-5 font-semibold text-white shadow-sm disabled:opacity-50"><LogOut size={17} /> {busy ? 'Closing…' : 'Check out & finish'}</MotionButton>}
          {completed && <div className="inline-flex min-h-11 w-full items-center justify-center gap-2 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] px-4 text-sm font-semibold text-[var(--av-text)]"><CheckCircle2 size={17} className="text-[var(--av-success)]" /> Workday complete</div>}
        </div>
      </div>
      {!today?.check_in_at && <p className="mt-3 flex items-center gap-2 text-xs text-[var(--av-text-muted)]"><LocateFixed size={13} /> Check in here before you start. Avenize records the session against today’s attendance record.</p>}
      {checkedIn && <p className="mt-3 flex items-center gap-2 text-xs text-[var(--av-text-muted)]"><ShieldCheck size={13} /> Session is open. The timer updates continuously until you check out.</p>}
    </section>
  )
}
