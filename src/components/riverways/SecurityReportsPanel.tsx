import { useCallback, useEffect, useState } from 'react'
import { RefreshCw, ShieldAlert } from 'lucide-react'
import { supabase } from '../../lib/supabase'

type Assignee = { user_id:string; email:string }
type ReportAction = { id:number; actor_user_id:string; action:string; before_value:string|null; after_value:string|null; reason:string; occurred_at:string }
type Report = { id:string; reporter_name:string; reporter_email:string; category:string; title:string; description:string; affected_url:string|null; reproduction_steps:string|null; status:string; severity:string; assigned_to:string|null; notification_state:string; notified_at:string|null; created_at:string }
const statuses = ['submitted','triaged','investigating','needs_reporter','resolved','closed']
const severities = ['untriaged','low','medium','high','critical']

export default function SecurityReportsPanel() {
  const [allowed,setAllowed] = useState<boolean|null>(null)
  const [reports,setReports] = useState<Report[]>([])
  const [assignees,setAssignees] = useState<Assignee[]>([])
  const [historyByReport,setHistoryByReport] = useState<Record<string,ReportAction[]>>({})
  const [historyOpen,setHistoryOpen] = useState<string|null>(null)
  const [busy,setBusy] = useState(false)
  const [error,setError] = useState('')
  const [reason,setReason] = useState('')

  const load = useCallback(async () => {
    setBusy(true); setError('')
    const permission = await supabase.rpc('has_riverways_permission',{p_permission:'security.reports.read'})
    if (permission.error || permission.data !== true) { setAllowed(false); setBusy(false); return }
    setAllowed(true)
    const [result, operators] = await Promise.all([
      supabase.rpc('riverways_list_security_reports',{p_limit:100}),
      supabase.rpc('riverways_list_security_report_assignees'),
    ])
    if (result.error || operators.error) setError('Unable to load restricted reports or authorized assignees.')
    else { setReports((result.data ?? []) as Report[]); setAssignees((operators.data ?? []) as Assignee[]) }
    setBusy(false)
  },[])
  useEffect(()=>{void load()},[load])

  const toggleHistory = async (reportId:string) => {
    if (historyOpen === reportId) { setHistoryOpen(null); return }
    setHistoryOpen(reportId)
    if (historyByReport[reportId]) return
    const result = await supabase.rpc('riverways_security_report_history',{p_report_id:reportId})
    if (result.error) { setError('Unable to load report action history.'); setHistoryOpen(null); return }
    setHistoryByReport(current=>({...current,[reportId]:(result.data ?? []) as ReportAction[]}))
  }

  const update = async (report:Report, status:string, severity:string, assignedTo:string|null) => {
    const note = reason.trim()
    if (note.length < 4) { setError('Enter a short reason before changing report workflow.'); return }
    setBusy(true); setError('')
    const result = await supabase.rpc('riverways_update_security_report',{
      p_report_id:report.id,p_status:status,p_severity:severity,p_assigned_to:assignedTo,p_reason:note,
    })
    if (result.error) setError('The report change was rejected.')
    else { setReason(''); setHistoryByReport(current=>{ const next={...current}; delete next[report.id]; return next }); await load(); return }
    setBusy(false)
  }

  if (allowed === false) return <div className="rounded-xl border border-white/10 bg-white/[0.03] p-6 text-sm text-slate-400">Security report access requires an explicit security.reports.read platform permission.</div>
  if (allowed === null) return <div className="p-6 text-sm text-slate-400">Checking security-report permission…</div>
  return <section className="space-y-4">
    <div className="flex flex-wrap items-center justify-between gap-3"><div><h2 className="text-lg font-semibold">Confidential vulnerability reports</h2><p className="mt-1 text-sm text-slate-400">Visible only to platform owners and explicitly granted security administrators.</p></div><button onClick={()=>void load()} disabled={busy} className="inline-flex items-center gap-2 rounded-lg border border-white/10 px-3 py-2 text-sm"><RefreshCw size={15}/> Refresh</button></div>
    <label className="block text-sm text-slate-300">Reason for next workflow change<input value={reason} onChange={e=>setReason(e.target.value)} maxLength={500} className="mt-1 w-full rounded-lg border border-white/10 bg-slate-900 px-3 py-2 text-white" placeholder="e.g. Initial triage completed" /></label>
    {error && <p role="alert" className="rounded-lg bg-red-950/50 p-3 text-sm text-red-200">{error}</p>}
    {busy && <p className="text-sm text-slate-400">Loading…</p>}
    {!busy && reports.length===0 && <div className="rounded-xl border border-white/10 p-6 text-sm text-slate-400"><ShieldAlert className="mb-2" />No reports received.</div>}
    {reports.map(report=><article key={report.id} className="rounded-xl border border-white/10 bg-white/[0.03] p-5">
      <div className="flex flex-wrap items-start justify-between gap-3"><div><p className="text-xs uppercase tracking-wider text-slate-500">{report.category} · {new Date(report.created_at).toLocaleString()}</p><h3 className="mt-1 font-semibold text-white">{report.title}</h3><p className="mt-1 text-xs text-slate-400">{report.reporter_name} · {report.reporter_email}</p></div><div className="text-right"><code className="block text-xs text-slate-500">{report.id}</code><span className={`mt-1 inline-block rounded-full px-2 py-1 text-[10px] uppercase tracking-wide ${report.notification_state === 'created' ? 'bg-emerald-500/10 text-emerald-300' : report.notification_state === 'failed' ? 'bg-red-500/10 text-red-300' : 'bg-amber-500/10 text-amber-300'}`}>Notification row {report.notification_state}</span></div></div>
      <p className="mt-4 whitespace-pre-wrap text-sm leading-6 text-slate-300">{report.description}</p>
      {report.affected_url && <p className="mt-3 break-all text-xs text-slate-400">Affected URL: {report.affected_url}</p>}
      {report.reproduction_steps && <details className="mt-3 text-sm"><summary className="cursor-pointer text-slate-300">Reproduction steps</summary><p className="mt-2 whitespace-pre-wrap text-slate-400">{report.reproduction_steps}</p></details>}
      <button onClick={()=>void toggleHistory(report.id)} className="mt-3 text-xs font-medium text-slate-300 underline underline-offset-4">{historyOpen === report.id ? 'Hide action history' : 'View action history'}</button>
      {historyOpen === report.id && <div className="mt-2 space-y-2 rounded-lg bg-black/20 p-3">{(historyByReport[report.id] ?? []).length === 0 ? <p className="text-xs text-slate-500">No workflow actions recorded.</p> : historyByReport[report.id].map(action=><div key={action.id} className="border-b border-white/5 pb-2 text-xs last:border-0"><p className="text-slate-300">{action.action.replaceAll('_',' ')} · {new Date(action.occurred_at).toLocaleString()}</p><p className="mt-1 text-slate-500">{action.before_value ?? '—'} → {action.after_value ?? '—'} · {action.reason}</p></div>)}</div>}
      <div className="mt-4 grid gap-3 sm:grid-cols-2">
        <label className="text-xs text-slate-400">Status<select disabled={busy} value={report.status} onChange={e=>void update(report,e.target.value,report.severity,report.assigned_to)} className="mt-1 w-full rounded-lg border border-white/10 bg-slate-900 p-2 text-sm text-white">{statuses.map(s=><option key={s}>{s}</option>)}</select></label>
        <label className="text-xs text-slate-400">Severity<select disabled={busy} value={report.severity} onChange={e=>void update(report,report.status,e.target.value,report.assigned_to)} className="mt-1 w-full rounded-lg border border-white/10 bg-slate-900 p-2 text-sm text-white">{severities.map(s=><option key={s}>{s}</option>)}</select></label>
        <label className="text-xs text-slate-400">Assigned security operator<select disabled={busy} value={report.assigned_to ?? ''} onChange={e=>void update(report,report.status,report.severity,e.target.value || null)} className="mt-1 w-full rounded-lg border border-white/10 bg-slate-900 p-2 text-sm text-white"><option value="">Unassigned</option>{assignees.map(a=><option key={a.user_id} value={a.user_id}>{a.email}</option>)}</select></label>
      </div>
    </article>)}
  </section>
}
