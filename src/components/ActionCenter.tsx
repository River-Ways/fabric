import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { Bell, BellOff, Calendar, Check, ChevronRight, Clock3, DollarSign, FileCheck2, ListTodo, MessageSquare, Sparkles, User, X, CircleDot, Play, Pause } from 'lucide-react'
import { Link } from 'react-router-dom'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'

type Notification = { id: string; type: string; title: string; message: string | null; link: string | null; is_read: boolean; created_at: string }
type AttendanceRecord = { id: string; check_in_at: string | null; check_out_at: string | null; work_hours: number | null; status: string | null }
type BreakRecord = { id: string; started_at: string; ended_at: string | null; duration_minutes: number | null; break_type: string }

type ActionItem = { id: string; title: string; message: string; href: string; kind: 'now' | 'attention' | 'upcoming' | 'recent'; icon: typeof Bell; tone: string; createdAt?: string }

const ICONS: Record<string, typeof Bell> = {
  meeting: Calendar, reminder: Calendar, task_assigned: ListTodo, task_due: ListTodo, task_completed: Check,
  invoice_overdue: DollarSign, invoice_paid: DollarSign, payment: DollarSign, leave_approved: Check,
  leave_rejected: X, mention: User, comment: MessageSquare, chat_message: MessageSquare, intelligence: Sparkles,
}
const PRIORITY: Record<string, number> = { invoice_overdue: 100, task_due: 90, leave_rejected: 85, payment: 75, reminder: 65, meeting: 60, task_assigned: 55, mention: 45, comment: 40, chat_message: 35, intelligence: 30 }
const attentionTypes = new Set(['invoice_overdue','task_due','leave_rejected','task_assigned','payment'])

function formatTime(value: string) {
  const diff = Math.max(0, Date.now() - new Date(value).getTime())
  const minutes = Math.floor(diff / 60000)
  if (minutes < 1) return 'Just now'
  if (minutes < 60) return `${minutes}m ago`
  const hours = Math.floor(minutes / 60)
  if (hours < 24) return `${hours}h ago`
  return `${Math.floor(hours / 24)}d ago`
}
function formatClock(value: string) { return new Intl.DateTimeFormat(undefined, { hour: 'numeric', minute: '2-digit' }).format(new Date(value)) }

export default function ActionCenter() {
  const { staff } = useAuth()
  const [open, setOpen] = useState(false)
  const [notifications, setNotifications] = useState<Notification[]>([])
  const [attendance, setAttendance] = useState<AttendanceRecord | null>(null)
  const [activeBreak, setActiveBreak] = useState<BreakRecord | null>(null)
  const [loading, setLoading] = useState(false)
  const ref = useRef<HTMLDivElement>(null)

  const load = useCallback(async () => {
    if (!staff?.id) return
    setLoading(true)
    try {
      const [n, a] = await Promise.all([
        supabase.from('notifications').select('id,type,title,message,link,is_read,created_at').or(`staff_id.eq.${staff.id},business_id.eq.${staff.business_id}`).order('created_at', { ascending: false }).limit(30),
        supabase.from('attendance_records').select('id,check_in_at,check_out_at,work_hours,status').eq('staff_id', staff.id).order('date', { ascending: false }).limit(1).maybeSingle(),
      ])
      if (!n.error) setNotifications((n.data ?? []) as Notification[])
      if (!a.error && a.data) {
        const record = a.data as AttendanceRecord
        setAttendance(record)
        const b = await supabase.from('attendance_breaks').select('id,started_at,ended_at,duration_minutes,break_type').eq('attendance_record_id', record.id).is('ended_at', null).maybeSingle()
        setActiveBreak(!b.error && b.data ? b.data as BreakRecord : null)
      } else {
        setAttendance(null); setActiveBreak(null)
      }
    } finally { setLoading(false) }
  }, [staff?.id, staff?.business_id])

  useEffect(() => { void load() }, [load])
  useEffect(() => {
    if (!staff?.id) return
    const channel = supabase.channel(`action-center:${Math.random().toString(36).slice(2)}`).on('postgres_changes', { event: '*', schema: 'public', table: 'notifications' }, () => void load()).subscribe()
    return () => { void supabase.removeChannel(channel) }
  }, [staff?.id, load])
  useEffect(() => {
    const close = (event: MouseEvent) => { if (ref.current && !ref.current.contains(event.target as Node)) setOpen(false) }
    if (open) document.addEventListener('mousedown', close)
    return () => document.removeEventListener('mousedown', close)
  }, [open])
  useEffect(() => {
    const onKey = (event: KeyboardEvent) => { if (event.key === 'Escape') setOpen(false) }
    if (open) document.addEventListener('keydown', onKey)
    return () => document.removeEventListener('keydown', onKey)
  }, [open])

  const markRead = useCallback(async (id: string) => {
    setNotifications(prev => prev.map(n => n.id === id ? { ...n, is_read: true } : n))
    await supabase.from('notifications').update({ is_read: true, read_at: new Date().toISOString() }).eq('id', id)
  }, [])
  const markAllRead = useCallback(async () => {
    const ids = notifications.filter(n => !n.is_read).map(n => n.id)
    if (!ids.length) return
    setNotifications(prev => prev.map(n => ({ ...n, is_read: true })))
    await supabase.from('notifications').update({ is_read: true, read_at: new Date().toISOString() }).in('id', ids)
  }, [notifications])
  const dismiss = useCallback(async (id: string) => {
    setNotifications(prev => prev.filter(n => n.id !== id))
    await supabase.from('notifications').delete().eq('id', id)
  }, [])

  const actionItems = useMemo<ActionItem[]>(() => {
    const result: ActionItem[] = []
    if (attendance?.check_in_at && !attendance.check_out_at) {
      result.push({ id: `attendance-${attendance.id}`, title: activeBreak ? 'You are on break' : 'You are currently working', message: activeBreak ? `Break started ${formatClock(activeBreak.started_at)}` : `Checked in ${formatClock(attendance.check_in_at)}`, href: '/app/attendance', kind: 'now', icon: activeBreak ? Pause : Play, tone: activeBreak ? 'text-[var(--av-warning)] bg-[var(--av-warning-soft)]' : 'text-[var(--av-success)] bg-[var(--av-success-soft)]' })
    }
    const sorted = [...notifications].sort((a,b) => ((b.is_read ? 0 : 1) - (a.is_read ? 0 : 1)) || ((PRIORITY[b.type] ?? 20) - (PRIORITY[a.type] ?? 20)) || (new Date(b.created_at).getTime() - new Date(a.created_at).getTime()))
    for (const n of sorted.slice(0, 12)) {
      const kind = !n.is_read && attentionTypes.has(n.type) ? 'attention' : n.type === 'meeting' || n.type === 'reminder' ? 'upcoming' : 'recent'
      const Icon = ICONS[n.type] ?? Bell
      result.push({ id: n.id, title: n.title, message: n.message ?? formatTime(n.created_at), href: n.link ?? '/app/notifications', kind, icon: Icon, tone: kind === 'attention' ? 'text-[var(--av-warning)] bg-[var(--av-warning-soft)]' : 'text-[var(--av-primary)] bg-[var(--av-primary-soft)]', createdAt: n.created_at })
    }
    return result
  }, [attendance, activeBreak, notifications])

  const groups = [
    { key: 'now', label: 'Now', items: actionItems.filter(i => i.kind === 'now') },
    { key: 'attention', label: 'Needs attention', items: actionItems.filter(i => i.kind === 'attention') },
    { key: 'upcoming', label: 'Upcoming', items: actionItems.filter(i => i.kind === 'upcoming') },
    { key: 'recent', label: 'Recent activity', items: actionItems.filter(i => i.kind === 'recent').slice(0, 6) },
  ]
  const unread = notifications.filter(n => !n.is_read).length
  const openCount = (attendance?.check_in_at && !attendance.check_out_at ? 1 : 0) + notifications.filter(n => !n.is_read && attentionTypes.has(n.type)).length

  return <div className="relative" ref={ref}>
    <button onClick={() => { setOpen(v => !v); if (!open) void load() }} className="relative p-2 rounded-xl hover:bg-black/10 transition-colors" aria-label={`Action Center${openCount ? ` (${openCount} items)` : ''}`} title="Action Center">
      <CircleDot size={20} className="text-black/60" />
      {openCount > 0 && <span className="absolute -top-0.5 -right-0.5 min-w-5 h-5 px-1 bg-[var(--av-danger)] text-white text-[10px] font-semibold rounded-full flex items-center justify-center">{openCount > 9 ? '9+' : openCount}</span>}
    </button>
    {open && <div className="absolute right-0 mt-2 w-[min(390px,calc(100vw-24px))] bg-[var(--av-surface)] rounded-2xl shadow-[var(--av-shadow-lg)] border border-[var(--av-border)] z-50 overflow-hidden">
      <div className="px-4 py-3.5 border-b border-[var(--av-border)] flex items-center justify-between">
        <div><p className="font-semibold text-[var(--av-text)]">Action Center</p><p className="text-xs text-[var(--av-text-muted)] mt-0.5">What needs your attention right now</p></div>
        <div className="flex items-center gap-1">{unread > 0 && <button onClick={() => void markAllRead()} className="text-xs font-medium text-[var(--av-primary)] px-2 py-1 rounded-lg hover:bg-[var(--av-primary-soft)]">Mark read</button>}<button onClick={() => setOpen(false)} className="p-1.5 rounded-lg hover:bg-[var(--av-surface-2)]" aria-label="Close"><X size={16} /></button></div>
      </div>
      <div className="max-h-[min(560px,70vh)] overflow-y-auto p-2">
        {loading && <div className="px-4 py-8 text-center text-sm text-[var(--av-text-muted)]"><div className="w-6 h-6 mx-auto border-2 border-[var(--av-border)] border-t-[var(--av-primary)] rounded-full animate-spin" /></div>}
        {!loading && actionItems.length === 0 && <div className="px-6 py-12 text-center"><BellOff size={28} className="mx-auto text-[var(--av-text-muted)] opacity-50" /><p className="mt-2 text-sm font-medium text-[var(--av-text)]">You're all caught up</p><p className="text-xs text-[var(--av-text-muted)] mt-1">New work, approvals and business events will appear here.</p></div>}
        {!loading && groups.map(group => group.items.length > 0 && <section key={group.key} className="mb-2 last:mb-0"><p className="px-2.5 py-2 text-[10px] font-semibold uppercase tracking-wider text-[var(--av-text-muted)]">{group.label}</p>{group.items.map(item => { const Icon = item.icon; const n = notifications.find(x => x.id === item.id); const content = <><div className={`w-8 h-8 rounded-xl flex items-center justify-center shrink-0 ${item.tone}`}><Icon size={15} /></div><div className="min-w-0 flex-1"><p className="text-sm font-medium text-[var(--av-text)] truncate">{item.title}</p><p className="text-xs text-[var(--av-text-muted)] line-clamp-2 mt-0.5">{item.message}</p>{item.createdAt && <p className="text-[10px] text-[var(--av-text-muted)] mt-1">{formatTime(item.createdAt)}</p>}</div><ChevronRight size={15} className="shrink-0 text-[var(--av-text-muted)]" /></>; return n ? <Link key={item.id} to={item.href} onClick={() => { void markRead(item.id); setOpen(false) }} className={`group flex items-center gap-3 p-2.5 rounded-xl hover:bg-[var(--av-surface-2)] ${!n.is_read ? 'bg-[var(--av-primary-soft)]/40' : ''}`}>{content}<button type="button" onClick={(e) => { e.preventDefault(); e.stopPropagation(); void dismiss(n.id) }} className="opacity-0 group-hover:opacity-100 p-1 rounded hover:bg-[var(--av-border)]" aria-label="Dismiss"><X size={12} /></button></Link> : <Link key={item.id} to={item.href} onClick={() => setOpen(false)} className="flex items-center gap-3 p-2.5 rounded-xl hover:bg-[var(--av-surface-2)]">{content}</Link> })}</section>)}
      </div>
      <div className="px-4 py-3 border-t border-[var(--av-border)] flex items-center justify-between"><Link to="/app/notifications" onClick={() => setOpen(false)} className="text-xs font-medium text-[var(--av-primary)]">View all notifications</Link><Link to="/app/attendance" onClick={() => setOpen(false)} className="text-xs text-[var(--av-text-muted)] hover:text-[var(--av-text)]">Attendance & breaks</Link></div>
    </div>}
  </div>
}
