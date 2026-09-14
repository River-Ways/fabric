import { useEffect, useState } from 'react'
import { Download, FileSpreadsheet, FileJson, Clock, CheckCircle, XCircle, RefreshCw, Plus } from 'lucide-react'
import { useAuth } from '../lib/AuthContext'
import { getUserExports, type ExportOptions } from '../lib/auditLogger'
import { supabase } from '../lib/supabase'

interface ExportRecord {
  id: string
  export_type: string
  entity_type: string
  status: string
  file_name?: string
  record_count?: number
  created_at: string
  download_count?: number
  expires_at?: string
}

const ENTITY_OPTIONS = [
  { value: 'contacts', label: 'Contacts' }, { value: 'tasks', label: 'Tasks' },
  { value: 'staff', label: 'Staff' }, { value: 'invoices', label: 'Invoices' },
  { value: 'quotes', label: 'Quotes' }, { value: 'projects', label: 'Projects' },
  { value: 'payments', label: 'Payments' }, { value: 'inventory', label: 'Inventory' },
  { value: 'documents', label: 'Documents' }, { value: 'all', label: 'Full Backup (owner/admin)' },
]
const FORMAT_OPTIONS = [
  { value: 'csv', label: 'CSV', icon: FileSpreadsheet, desc: 'Excel / Sheets' },
  { value: 'json', label: 'JSON', icon: FileJson, desc: 'Developers / systems' },
]

function downloadFile(content: string, filename: string, mimeType: string) {
  const blob = new Blob([content], { type: mimeType })
  const url = URL.createObjectURL(blob)
  const link = document.createElement('a')
  link.href = url
  link.download = filename
  document.body.appendChild(link)
  link.click()
  link.remove()
  setTimeout(() => URL.revokeObjectURL(url), 0)
}

export default function DataExportPage() {
  const { staff } = useAuth()
  const [exports, setExports] = useState<ExportRecord[]>([])
  const [loading, setLoading] = useState(true)
  const [showModal, setShowModal] = useState(false)
  const [exporting, setExporting] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [exportForm, setExportForm] = useState<ExportOptions>({ entityType: 'contacts', format: 'csv' })

  async function loadExports() {
    if (!staff?.business_id) return
    setLoading(true)
    try { setExports((await getUserExports(50)) as ExportRecord[]) }
    catch { setError('Unable to load export history.') }
    finally { setLoading(false) }
  }
  useEffect(() => { loadExports() }, [staff?.business_id])

  async function invokeExport(action: 'request' | 'download', exportId?: string) {
    const body = action === 'request'
      ? { action, entityType: exportForm.entityType, format: exportForm.format }
      : { action, exportId }
    const { data, error: invokeError } = await supabase.functions.invoke('data-export', { body })
    if (invokeError || data?.error) throw new Error(data?.error || invokeError?.message || 'Export failed')
    if (typeof data?.content !== 'string') throw new Error('Export response was invalid')
    downloadFile(data.content, data.export?.file_name || `avenize-export.${action === 'request' ? exportForm.format : 'json'}`, data.mimeType || 'application/octet-stream')
  }

  async function handleExport() {
    setExporting(true); setError(null)
    try { await invokeExport('request'); setShowModal(false); await loadExports() }
    catch (e) { setError(e instanceof Error ? e.message : 'Export failed') }
    finally { setExporting(false) }
  }
  async function handleDownload(exp: ExportRecord) {
    setError(null)
    try { await invokeExport('download', exp.id); await loadExports() }
    catch (e) { setError(e instanceof Error ? e.message : 'Download failed') }
  }

  return <div className="max-w-7xl mx-auto pb-20">
    <div className="flex items-center justify-between mb-6">
      <div><h1 className="text-2xl font-bold">Data Export</h1><p className="text-sm text-black/60">Controlled, audited business-data exports.</p></div>
      <button onClick={() => { setError(null); setShowModal(true) }} className="flex items-center gap-2 px-4 py-2 rounded-lg bg-[var(--av-primary,#4285F4)] text-white text-sm"><Plus size={16}/> New Export</button>
    </div>
    {error && <div role="alert" className="mb-4 rounded-xl border border-[var(--av-danger)]/20 bg-[var(--av-danger-soft)] px-4 py-3 text-sm">{error}</div>}
    <div className="mb-6 rounded-xl border border-black/[0.06] bg-white p-4 text-sm text-black/70">Exports are generated server-side, tenant-scoped, permission-checked, rate-limited, capped at 5,000 records, and scrubbed for credential-like fields. Sensitive exports require owner/admin permission.</div>
    <div className="bg-white rounded-2xl border border-black/[0.06] overflow-hidden">
      <div className="p-4 border-b border-black/[0.06]"><h2 className="font-semibold">Recent Exports</h2></div>
      {loading ? <div className="p-12 text-center"><RefreshCw size={24} className="mx-auto animate-spin"/></div> : exports.length === 0 ? <div className="p-12 text-center text-black/60"><Download size={32} className="mx-auto mb-2"/><p>No exports yet</p></div> : <div className="divide-y divide-black/[0.06]">{exports.map(exp => <div key={exp.id} className="p-4 flex items-center gap-4">
        <div className="w-11 h-11 rounded-xl bg-[var(--av-primary-soft)] flex items-center justify-center"><Download size={20}/></div>
        <div className="flex-1"><div className="font-medium">{exp.entity_type}</div><div className="text-sm text-black/60 flex gap-3 mt-1"><span className="uppercase">{exp.export_type}</span><span>•</span><span>{exp.record_count?.toLocaleString() || 0} records</span><span>•</span><span>{new Date(exp.created_at).toLocaleDateString()}</span></div></div>
        <span className="text-xs inline-flex items-center gap-1">{exp.status === 'completed' ? <CheckCircle size={14}/> : exp.status === 'failed' ? <XCircle size={14}/> : <Clock size={14}/>} {exp.status}</span>
        {exp.status === 'completed' && <button onClick={() => handleDownload(exp)} className="px-3 py-2 rounded-lg bg-[var(--av-primary,#4285F4)] text-white text-sm">Download</button>}
      </div>)}</div>}
    </div>
    {showModal && <div className="fixed inset-0 z-50 bg-black/50 flex items-center justify-center p-4"><div className="bg-white rounded-2xl shadow-2xl w-full max-w-lg">
      <div className="p-6 border-b border-black/[0.06]"><h2 className="text-xl font-bold">Export Data</h2><p className="text-sm text-black/60 mt-1">The server enforces tenant scope, permissions and export limits.</p></div>
      <div className="p-6 space-y-5">
        <div><label className="block text-sm font-medium mb-2">What to Export</label><select value={exportForm.entityType} onChange={e => setExportForm({...exportForm, entityType:e.target.value})} className="w-full px-4 py-3 rounded-xl border border-black/10">{ENTITY_OPTIONS.map(o => <option key={o.value} value={o.value}>{o.label}</option>)}</select></div>
        <div><label className="block text-sm font-medium mb-2">Format</label><div className="grid grid-cols-2 gap-3">{FORMAT_OPTIONS.map(f => { const Icon=f.icon; const selected=exportForm.format===f.value; return <button key={f.value} type="button" onClick={()=>setExportForm({...exportForm,format:f.value as ExportOptions['format']})} className={`p-4 rounded-xl border-2 text-left ${selected?'border-[var(--av-primary,#4285F4)] bg-[var(--av-primary,#4285F4)]/5':'border-black/10'}`}><Icon size={22}/><div className="font-medium mt-2">{f.label}</div><div className="text-xs text-black/60 mt-1">{f.desc}</div></button>})}</div></div>
        <div className="rounded-xl bg-black/[0.03] p-4 text-xs text-black/60">Maximum 5,000 records per export. Full backup, staff, payments and documents are restricted to owners/admins. Downloads are re-authorized server-side.</div>
      </div>
      <div className="p-6 border-t border-black/[0.06] flex justify-end gap-3"><button onClick={()=>setShowModal(false)} className="px-4 py-2 rounded-lg border border-black/10">Cancel</button><button disabled={exporting} onClick={handleExport} className="px-4 py-2 rounded-lg bg-[var(--av-primary,#4285F4)] text-white disabled:opacity-50">{exporting?'Generating…':'Generate Export'}</button></div>
    </div></div>}
  </div>
}
