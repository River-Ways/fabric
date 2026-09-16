import { useEffect, useMemo, useState } from 'react'
import { Link } from 'react-router-dom'
import { AlertTriangle, ArrowRight, Bell, Check, CheckCircle2, Clock3, Command, Plus, Search, Sparkles, TrendingUp, Users2, Wallet } from 'lucide-react'
import { useAuth } from '../lib/AuthContext'
import { useToast } from '../components/Toast'
import { supabase } from '../lib/supabase'
import { useExperienceContext } from '../lib/useExperienceContext'

type Stats = { revenue: number; revenueChange: number; pipeline: number; opportunities: number; people: number; tasks: number; overdue: number; overdueInvoices: number; staleDeals: number; activeProjects: number }
type Task = { id: string; title: string; due_date: string | null; priority: string | null }
type Attendance = { check_in_at: string | null; check_out_at: string | null; work_hours: number | null; date: string | null }
type Attention = { id: string; label: string; detail: string; to: string; tone: 'bad' | 'warn' }
const EMPTY: Stats = { revenue: 0, revenueChange: 0, pipeline: 0, opportunities: 0, people: 0, tasks: 0, overdue: 0, overdueInvoices: 0, staleDeals: 0, activeProjects: 0 }
const money = (value: number) => value >= 1_000_000_000 ? `₦${(value / 1_000_000_000).toFixed(1)}B` : value >= 1_000_000 ? `₦${(value / 1_000_000).toFixed(1)}M` : value >= 1_000 ? `₦${(value / 1_000).toFixed(0)}k` : `₦${value.toLocaleString()}`
const formatTime = (value: string | null) => value ? new Date(value).toLocaleTimeString(undefined, { hour: '2-digit', minute: '2-digit' }) : '—'
const localDateKey = (date = new Date()) => { const y = date.getFullYear(); const m = String(date.getMonth() + 1).padStart(2, '0'); const d = String(date.getDate()).padStart(2, '0'); return `${y}-${m}-${d}` }

function ActionLink({ to, children, primary = false }: { to: string; children: React.ReactNode; primary?: boolean }) {
  return <Link to={to} className={primary ? 'av-home-primary' : 'av-home-secondary'}>{children}</Link>
}

export default function Dashboard() {
  const { staff } = useAuth()
  const { showToast } = useToast()
  const { isToolActive, isPrivileged } = useExperienceContext()
  const [stats, setStats] = useState<Stats>(EMPTY)
  const [tasks, setTasks] = useState<Task[]>([])
  const [activities, setActivities] = useState<{ id: string; label: string; value: string }[]>([])
  const [attendance, setAttendance] = useState<Attendance | null>(null)
  const [loading, setLoading] = useState(true)
  const [busyPresence, setBusyPresence] = useState(false)
  const [query, setQuery] = useState('')
  const [nowMs, setNowMs] = useState(() => Date.now())
  const hasFinance = isToolActive('finance')
  const hasCRM = isToolActive('crm')
  const hasProjects = isToolActive('projects')
  const hasPeople = isToolActive('people')
  const todayKey = localDateKey()

  useEffect(() => {
    if (!staff?.business_id) return
    let cancelled = false
    const load = async () => {
      setLoading(true)
      const bid = staff.business_id
      const [taskResult, peopleResult, invoiceResult, dealResult, projectResult, attendanceResult] = await Promise.all([
        supabase.from('tasks').select('id,title,due_date,priority,status').eq('business_id', bid).eq('status', 'pending').order('due_date', { ascending: true }).limit(8),
        supabase.from('staff').select('id').eq('business_id', bid),
        hasFinance ? supabase.from('invoices').select('total,status,created_at').eq('business_id', bid) : Promise.resolve({ data: [] as any[], error: null }),
        hasCRM ? supabase.from('deals').select('value,stage,created_at').eq('business_id', bid) : Promise.resolve({ data: [] as any[], error: null }),
        hasProjects ? supabase.from('projects').select('id,status').eq('business_id', bid) : Promise.resolve({ data: [] as any[], error: null }),
        supabase.from('attendance_records').select('check_in_at,check_out_at,work_hours,date').eq('staff_id', staff.id).order('date', { ascending: false }).limit(1),
      ])
      if (cancelled) return
      const now = new Date(); const month = now.getMonth(); const year = now.getFullYear(); const previousMonth = month === 0 ? 11 : month - 1; const previousYear = month === 0 ? year - 1 : year
      const pending = (taskResult.data || []) as Task[]
      const overdue = pending.filter(t => t.due_date && new Date(t.due_date) < now).length
      const invoices = invoiceResult.data || []; const paid = invoices.filter((i: any) => i.status === 'paid')
      const revenue = paid.filter((i: any) => { const d = new Date(i.created_at); return d.getMonth() === month && d.getFullYear() === year }).reduce((s: number, i: any) => s + Number(i.total || 0), 0)
      const previousRevenue = paid.filter((i: any) => { const d = new Date(i.created_at); return d.getMonth() === previousMonth && d.getFullYear() === previousYear }).reduce((s: number, i: any) => s + Number(i.total || 0), 0)
      const revenueChange = previousRevenue ? Math.round(((revenue - previousRevenue) / previousRevenue) * 100) : 0
      const overdueInvoices = invoices.filter((i: any) => !['paid', 'draft', 'cancelled'].includes(i.status) && new Date(i.created_at) < new Date(now.getTime() - 30 * 86400000)).length
      const deals = dealResult.data || []; const openDeals = deals.filter((d: any) => !['won', 'lost'].includes(d.stage)); const pipeline = openDeals.reduce((s: number, d: any) => s + Number(d.value || 0), 0); const staleDeals = openDeals.filter((d: any) => d.created_at && new Date(d.created_at) < new Date(now.getTime() - 14 * 86400000)).length
      const projects = projectResult.data || []; const activeProjects = projects.filter((p: any) => !['completed', 'cancelled'].includes(p.status)).length
      setStats({ revenue, revenueChange, pipeline, opportunities: openDeals.length, people: peopleResult.data?.length || 0, tasks: pending.length, overdue, overdueInvoices, staleDeals, activeProjects })
      setTasks(pending)
      const latest = attendanceResult.data?.[0]
      setAttendance(latest ? { check_in_at: latest.check_in_at, check_out_at: latest.check_out_at, work_hours: latest.work_hours, date: latest.date } : null)
      const dealActivities = deals.slice(0, 4).map((d: any, index: number) => ({ id: `d-${index}`, label: `${d.stage || 'New'} opportunity`, value: money(Number(d.value || 0)) }))
      const invoiceActivities = invoices.slice(0, 4).map((i: any, index: number) => ({ id: `i-${index}`, label: `${i.status || 'New'} invoice`, value: money(Number(i.total || 0)) }))
      setActivities(dealActivities.length ? dealActivities : invoiceActivities); setLoading(false)
    }
    load().catch(() => setLoading(false)); return () => { cancelled = true }
  }, [staff?.business_id, staff?.id, hasFinance, hasCRM, hasProjects])

  useEffect(() => {
    if (!attendance?.check_in_at || attendance.check_out_at) return
    const timer = window.setInterval(() => setNowMs(Date.now()), 1000)
    return () => window.clearInterval(timer)
  }, [attendance?.check_in_at, attendance?.check_out_at])

  const firstName = staff?.full_name?.split(' ')[0] || staff?.name?.split(' ')[0] || 'there'
  const isToday = attendance?.date === todayKey
  const working = Boolean(isToday && attendance?.check_in_at && !attendance?.check_out_at)
  const completed = Boolean(isToday && attendance?.check_in_at && attendance?.check_out_at)
  const previousOpen = Boolean(attendance?.date && attendance.date !== todayKey && attendance.check_in_at && !attendance.check_out_at)
  const elapsed = useMemo(() => {
    if (!attendance?.check_in_at || !working) return completed && attendance?.work_hours ? `${Number(attendance.work_hours).toFixed(1)}h` : 'Not started'
    const minutes = Math.max(0, Math.floor((nowMs - new Date(attendance.check_in_at).getTime()) / 60000)); return `${Math.floor(minutes / 60)}h ${String(minutes % 60).padStart(2, '0')}m`
  }, [attendance, working, completed, nowMs])
  const attention: Attention[] = []
  if (previousOpen) attention.push({ id: 'attendance', label: 'Yesterday’s work session is still open', detail: 'Close the previous session before starting a new workday.', to: '/app/attendance', tone: 'bad' })
  if (stats.overdue > 0) attention.push({ id: 'tasks', label: `${stats.overdue} overdue task${stats.overdue === 1 ? '' : 's'}`, detail: 'Work is waiting beyond its due date.', to: '/app/tasks', tone: 'bad' })
  if (hasFinance && stats.overdueInvoices > 0) attention.push({ id: 'invoices', label: `${stats.overdueInvoices} invoice${stats.overdueInvoices === 1 ? '' : 's'} need attention`, detail: 'Unpaid items have been open for more than 30 days.', to: '/app/payments', tone: 'bad' })
  if (hasCRM && stats.staleDeals > 0) attention.push({ id: 'deals', label: `${stats.staleDeals} opportunit${stats.staleDeals === 1 ? 'y' : 'ies'} has gone quiet`, detail: 'Open opportunities have had no recent movement.', to: '/app/crm', tone: 'warn' })
  if (!attention.length && stats.tasks > 0) attention.push({ id: 'work', label: `${stats.tasks} task${stats.tasks === 1 ? '' : 's'} in your queue`, detail: 'Your next work is ready.', to: '/app/tasks', tone: 'warn' })
  const filteredTasks = tasks.filter(t => !query || t.title.toLowerCase().includes(query.toLowerCase()))
  const primaryState = hasFinance && stats.revenue > 0 ? { title: stats.revenueChange < 0 ? 'Revenue needs a closer look.' : 'The business is moving forward.', detail: `Revenue is ${stats.revenueChange >= 0 ? 'up' : 'down'} ${Math.abs(stats.revenueChange)}% versus last month.`, to: '/app/finance' } : hasCRM && stats.pipeline > 0 ? { title: 'Your pipeline is active.', detail: `${stats.opportunities} open opportunities represent ${money(stats.pipeline)} in potential value.`, to: '/app/crm' } : { title: attention.length ? 'A few things need your attention.' : 'You have a clear operating state.', detail: attention.length ? attention[0].detail : 'There are no urgent signals requiring action right now.', to: attention.length ? attention[0].to : '/app/tasks' }

  const performPresence = async (kind: 'clock_in' | 'clock_out') => {
    if (!staff?.id || busyPresence) return
    setBusyPresence(true); let position: GeolocationPosition | null = null
    try { if (navigator.geolocation) position = await new Promise<GeolocationPosition>((resolve, reject) => navigator.geolocation.getCurrentPosition(resolve, reject, { enableHighAccuracy: true, timeout: 7000, maximumAge: 30000 })) } catch { /* policy decides whether location is required */ }
    const payload = { p_lat: position?.coords.latitude ?? null, p_lng: position?.coords.longitude ?? null, p_accuracy_meters: position?.coords.accuracy ?? null, p_device: navigator.userAgent.slice(0, 240), p_network_state: navigator.onLine ? 'online' : 'offline', p_client_event_id: crypto.randomUUID() }
    try {
      const { error } = await supabase.rpc(kind === 'clock_in' ? 'clock_in_staff' : 'clock_out_staff', payload); if (error) throw error
      showToast(kind === 'clock_in' ? 'Workday started.' : 'Workday completed.', 'success')
      const { data } = await supabase.from('attendance_records').select('check_in_at,check_out_at,work_hours,date').eq('staff_id', staff.id).order('date', { ascending: false }).limit(1)
      const latest = data?.[0]
      setAttendance(latest ? { check_in_at: latest.check_in_at, check_out_at: latest.check_out_at, work_hours: latest.work_hours, date: latest.date } : null)
    } catch (error: any) { showToast(String(error?.message || '').includes('OUTSIDE_GEOFENCE') ? 'You are outside the allowed work location.' : 'We could not record that action. Nothing was silently discarded.', 'error') } finally { setBusyPresence(false) }
  }

  if (loading) return <div className="av-home"><div className="av-home-hero"><div><div className="h-3 w-24 rounded bg-black/10 animate-pulse" /><div className="mt-3 h-10 w-72 rounded bg-black/10 animate-pulse" /></div></div><div className="av-home-state animate-pulse" /><div className="av-home-metrics">{[1,2,3,4].map(i => <div key={i} className="av-home-metric h-28 animate-pulse bg-black/5" />)}</div></div>

  return <div className="av-home av-global-redesign">
    <section className="av-home-hero"><div><p className="av-home-kicker">Today · {staff?.business_name || 'Your business'}</p><h1 className="av-home-title">Good morning, {firstName}.</h1><p className="av-home-subtitle">See what changed. Understand what matters. Make the next move.</p></div><div className="flex gap-2"><div className="av-home-command"><Search size={17}/><input value={query} onChange={e => setQuery(e.target.value)} aria-label="Search your work" placeholder="Search your work" className="min-w-0 flex-1 bg-transparent outline-none text-sm text-[var(--av-ink)] placeholder:text-[var(--av-ink-3)]"/><kbd className="text-[11px] px-1.5 py-0.5 rounded bg-black/5 whitespace-nowrap"><Command size={11} className="inline"/>K</kbd></div><Link to="/app/notifications" className="av-home-secondary !min-h-0 !w-auto !px-3" aria-label="Notifications"><Bell size={17}/></Link></div></section>

    <section className="av-home-work" aria-label="Workday"><div><strong>{previousOpen ? 'Previous workday needs closing' : completed ? 'Workday complete' : working ? `Workday active · ${elapsed}` : 'Ready when you are.'}</strong><span>{previousOpen ? `Session from ${attendance?.date} is still open. Review attendance before starting today.` : completed ? `Started ${formatTime(attendance?.check_in_at || null)} · Finished ${formatTime(attendance?.check_out_at || null)}` : working ? `Checked in at ${formatTime(attendance?.check_in_at || null)}. Take a break when you need one.` : 'Start your workday when you are ready. Avenize will keep the session visible.'}</span></div>{!completed && !working && !previousOpen && <button type="button" onClick={() => void performPresence('clock_in')} disabled={busyPresence} className="av-home-primary">{busyPresence ? 'Starting…' : 'Start my workday'}</button>}{working && <button type="button" onClick={() => void performPresence('clock_out')} disabled={busyPresence} className="av-home-secondary">{busyPresence ? 'Finishing…' : 'Check out & finish'}</button>}{(completed || previousOpen) && <Link to="/app/attendance" className="av-home-secondary">Review attendance</Link>}</section>

    <section className="av-home-grid"><div className="av-home-state"><div><p className="eyebrow av-home-kicker">Business state</p><h2>{primaryState.title}</h2><p className="mt-3 text-sm leading-6">{primaryState.detail}</p></div><Link to={primaryState.to} className="move mt-8">Review state <ArrowRight size={16} className="ml-2"/></Link></div><div className="av-home-signal"><p className="av-home-kicker">Next move</p><h3>{attention.length ? attention[0].label : 'Keep the operating rhythm.'}</h3><p className="mt-2 text-sm leading-6 text-[var(--av-ink-3)]">{attention.length ? attention[0].detail : 'Nothing urgent is asking for intervention. Your next useful action is already available below.'}</p><div className="mt-5 flex flex-wrap gap-2"><ActionLink to={attention.length ? attention[0].to : '/app/tasks'} primary>{attention.length ? 'Review now' : 'Open my work'} <ArrowRight size={15} className="ml-2"/></ActionLink><ActionLink to="/app/capture"><Plus size={15} className="mr-2"/>Capture</ActionLink></div></div></section>

    <section className="av-home-metrics" aria-label="Business signals">{hasFinance && <Metric label="Revenue" value={money(stats.revenue)} meta={`${stats.revenueChange >= 0 ? '+' : ''}${stats.revenueChange}% vs last month`} icon={Wallet}/>} {hasCRM && <Metric label="Pipeline" value={money(stats.pipeline)} meta={`${stats.opportunities} open opportunities`} icon={TrendingUp}/>} {hasPeople && <Metric label="People" value={String(stats.people)} meta="In your business" icon={Users2}/>}<Metric label="Attention" value={String(attention.length)} meta={attention.length ? 'Needs review' : 'All clear'} icon={AlertTriangle}/></section>

    <section className="av-home-columns"><div className="av-home-panel"><div className="av-home-panel-header"><div><p className="av-home-kicker">Work</p><h2 className="av-home-panel-title">What needs doing</h2></div><Link to="/app/tasks" className="text-sm font-semibold">View all</Link></div><div className="av-home-list">{filteredTasks.slice(0, 6).map(task => <Link key={task.id} to="/app/tasks" className="av-home-list-item hover:bg-[#fafaf8]"><CheckCircle2 size={18} className="text-[var(--av-ink-3)]"/><div className="grow"><div className="title">{task.title}</div><div className="meta">{task.due_date ? `Due ${new Date(task.due_date).toLocaleDateString()}` : 'No due date'}{task.priority ? ` · ${task.priority}` : ''}</div></div><ArrowRight size={15} className="text-[var(--av-ink-3)]"/></Link>)}{!filteredTasks.length && <div className="av-home-empty"><Check size={20} className="mx-auto mb-2 text-[var(--av-good)]"/><p className="font-medium text-[var(--av-ink)]">Nothing in your queue.</p><p className="mt-1 text-xs">A clear queue is a valid business state.</p></div>}</div></div><div className="av-home-panel"><div className="av-home-panel-header"><div><p className="av-home-kicker">Attention</p><h2 className="av-home-panel-title">Signals worth reviewing</h2></div><Bell size={17} className="text-[var(--av-ink-3)]"/></div><div className="av-home-attention px-5 pb-5">{attention.slice(0, 4).map(item => <Link to={item.to} key={item.id}><span className={`dot ${item.tone === 'bad' ? 'bad' : ''}`}/><span className="grow"><strong className="block text-sm">{item.label}</strong><span className="mt-1 block text-xs text-[var(--av-ink-3)]">{item.detail}</span></span><ArrowRight size={15} className="text-[var(--av-ink-3)]"/></Link>)}{!attention.length && <div className="av-home-empty"><CheckCircle2 size={20} className="mx-auto mb-2 text-[var(--av-good)]"/><p className="font-medium text-[var(--av-ink)]">Nothing needs intervention.</p><p className="mt-1 text-xs">Avenize will surface the next meaningful signal here.</p></div>}</div></div></section>

    {isPrivileged && activities.length > 0 && <section className="av-home-panel"><div className="av-home-panel-header"><div><p className="av-home-kicker">Recent movement</p><h2 className="av-home-panel-title">What changed recently</h2></div><Clock3 size={17} className="text-[var(--av-ink-3)]"/></div><div className="av-home-list">{activities.map(activity => <div key={activity.id} className="av-home-list-item"><span className="h-2 w-2 rounded-full bg-[var(--av-ink-3)]"/><div className="grow"><div className="title">{activity.label}</div></div><span className="text-xs text-[var(--av-ink-3)]">{activity.value}</span></div>)}</div></section>}

    {stats.tasks === 0 && stats.people === 0 && stats.revenue === 0 && <section className="av-home-signal"><p className="av-home-kicker">Build your operating baseline</p><h3>Start with the work your business already does.</h3><p className="mt-2 text-sm leading-6 text-[var(--av-ink-3)]">Add your first customer, task or financial record. Avenize will build the business state from your own data instead of inventing a dashboard.</p><div className="mt-5 flex flex-wrap gap-2"><ActionLink to="/app/capture" primary>Capture something <Sparkles size={15} className="ml-2"/></ActionLink><ActionLink to="/app/crm">Add customer</ActionLink></div></section>}
  </div>
}

function Metric({ label, value, meta, icon: Icon }: { label: string; value: string; meta: string; icon: typeof Wallet }) {
  return <div className="av-home-metric"><div className="flex items-center justify-between"><span className="label">{label}</span><Icon size={16} className="text-[var(--av-ink-3)]"/></div><div className="value">{value}</div><div className="meta">{meta}</div></div>
}
