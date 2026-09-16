import { useEffect, useMemo, useState } from 'react'
import { Link } from 'react-router-dom'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useToast } from '../components/Toast'
import { FileText, Shield, Trash2, CheckCircle2, ExternalLink, Scale, Lock, Download, AlertTriangle } from 'lucide-react'

type LegalDoc = { id: string; slug: string; document_type: string; title: string; version: string; jurisdiction: string; effective_at: string; content_markdown: string }

const PUBLIC_DOCS = [
  ['terms-of-service','Terms of Service'], ['eula','End User License Agreement'], ['privacy-policy','Privacy Policy'],
  ['data-processing-addendum','Data Processing Addendum'], ['acceptable-use-policy','Acceptable Use Policy'],
  ['refund-cancellation-policy','Refund & Cancellation Policy'], ['cookie-policy','Cookie Policy'],
  ['ai-terms','AI & Sarah Terms'], ['recording-policy','Recording & Meeting Policy'],
  ['intellectual-property-policy','Intellectual Property Policy'], ['security-policy','Security Policy'],
  ['retention-policy','Data Retention & Deletion'], ['subprocessors','Subprocessor Register'],
  ['sla','Service Level Framework'], ['master-services-agreement','Enterprise MSA Framework'],
]

export default function LegalComplianceCenter() {
  const { session } = useAuth()
  const { showToast } = useToast()
  const [docs, setDocs] = useState<LegalDoc[]>([])
  const [selected, setSelected] = useState<LegalDoc | null>(null)
  const [deletionStatus, setDeletionStatus] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)

  useEffect(() => {
    void loadDocs()
    if (session?.user.id) void loadDeletionStatus()
  }, [session?.user.id])

  async function loadDocs() {
    const { data } = await supabase.from('legal_documents').select('id,slug,document_type,title,version,jurisdiction,effective_at,content_markdown').eq('is_public', true).order('document_type')
    setDocs((data as LegalDoc[]) || [])
  }

  async function loadDeletionStatus() {
    const { data } = await supabase.from('account_deletion_requests').select('status,requested_at').order('requested_at', { ascending: false }).limit(1).maybeSingle()
    setDeletionStatus(data?.status || null)
  }

  async function requestDeletion() {
    if (!session?.user.id || busy) return
    if (!window.confirm('Request deletion of your Avenize account? Avenize will process the request according to legal retention and organizational data rules.')) return
    setBusy(true)
    const { data, error } = await supabase.rpc('request_account_deletion', { p_reason: 'User initiated in-app account deletion request' })
    setBusy(false)
    if (error) { showToast(error.message, 'error'); return }
    setDeletionStatus(data?.status || 'requested')
    showToast('Account deletion request received.', 'success')
  }

  const grouped = useMemo(() => PUBLIC_DOCS.map(([slug, label]) => ({ slug, label, doc: docs.find(d => d.slug === slug) })).filter(x => x.doc), [docs])

  return (
    <div className="p-6 max-w-6xl mx-auto pb-24">
      <div className="mb-8">
        <div className="flex items-center gap-3">
          <div className="w-11 h-11 rounded-2xl flex items-center justify-center" style={{ background: 'var(--av-primary-soft)' }}><Scale className="w-5 h-5" style={{ color: 'var(--av-primary)' }} /></div>
          <div><h1 className="text-2xl font-semibold" style={{ color: 'var(--av-text)' }}>Legal & Privacy Center</h1><p className="text-sm" style={{ color: 'var(--av-text-secondary)' }}>Terms, privacy, consent, data rights and account controls in one place.</p></div>
        </div>
      </div>

      <div className="grid md:grid-cols-3 gap-4 mb-8">
        <div className="rounded-2xl p-5 bg-white border border-black/[0.06]"><Shield className="w-5 h-5 mb-3" style={{ color: 'var(--av-success)' }} /><h2 className="font-medium">Privacy controls</h2><p className="text-sm mt-1 text-black/60">Request access, export, correction, restriction, objection, portability or erasure.</p><Link to="/app/data-export" className="inline-flex items-center gap-1 mt-4 text-sm font-medium" style={{ color: 'var(--av-primary)' }}>Open data tools <ExternalLink size={13}/></Link></div>
        <div className="rounded-2xl p-5 bg-white border border-black/[0.06]"><Lock className="w-5 h-5 mb-3" style={{ color: 'var(--av-primary)' }} /><h2 className="font-medium">Security & consent</h2><p className="text-sm mt-1 text-black/60">Review the rules governing security, AI, recordings, subprocessors and retention.</p><Link to="/app/settings/security" className="inline-flex items-center gap-1 mt-4 text-sm font-medium" style={{ color: 'var(--av-primary)' }}>Security settings <ExternalLink size={13}/></Link></div>
        <div className="rounded-2xl p-5 bg-white border border-[var(--av-danger)]/20"><Trash2 className="w-5 h-5 mb-3" style={{ color: 'var(--av-danger)' }} /><h2 className="font-medium">Delete account</h2><p className="text-sm mt-1 text-black/60">You can initiate deletion in-app. Legal, tax, security or organizational records may be retained where required.</p>{session ? <button onClick={requestDeletion} disabled={busy || !!deletionStatus} className="mt-4 px-4 py-2 rounded-lg text-sm font-medium text-white bg-[var(--av-danger)] disabled:opacity-50">{deletionStatus ? `Request ${deletionStatus}` : busy ? 'Submitting…' : 'Request account deletion'}</button> : <Link to="/login" className="inline-flex items-center gap-1 mt-4 text-sm font-medium" style={{ color: 'var(--av-primary)' }}>Sign in to manage deletion <ExternalLink size={13}/></Link>}</div>
      </div>

      <div className="rounded-2xl border border-[var(--av-warning)]/25 bg-[var(--av-warning-soft)] p-4 mb-8 flex gap-3"><AlertTriangle className="w-5 h-5 shrink-0" style={{ color: 'var(--av-warning)' }}/><div><p className="font-medium text-sm">Business data is not the same as personal account data.</p><p className="text-xs mt-1 text-black/60">Deleting an individual account does not automatically destroy records owned by an organization. Workspace administrators, retention rules and lawful holds can control business records.</p></div></div>

      <div className="grid md:grid-cols-2 gap-3">
        {grouped.map(({ slug, label, doc }) => <button key={slug} onClick={() => setSelected(doc!)} className="text-left rounded-xl bg-white border border-black/[0.06] p-4 hover:border-[var(--av-primary)]/30 transition"><div className="flex items-start gap-3"><FileText className="w-5 h-5 shrink-0 mt-0.5" style={{ color: 'var(--av-primary)' }}/><div className="flex-1"><div className="font-medium">{label}</div><div className="text-xs text-black/50 mt-1">Version {doc!.version} · Effective {new Date(doc!.effective_at).toLocaleDateString()}</div></div><CheckCircle2 className="w-4 h-4 text-[var(--av-success)]" /></div></button>)}
      </div>

      {selected && <div className="fixed inset-0 z-50 bg-black/40 p-4 flex items-center justify-center" onClick={() => setSelected(null)}><div className="bg-white rounded-2xl max-w-3xl w-full max-h-[85vh] overflow-auto p-6" onClick={e => e.stopPropagation()}><div className="flex items-start justify-between gap-4 mb-5"><div><h2 className="text-xl font-semibold">{selected.title}</h2><p className="text-xs text-black/50 mt-1">Version {selected.version} · {selected.jurisdiction}</p></div><button onClick={() => setSelected(null)} className="text-sm text-black/50">Close</button></div><pre className="whitespace-pre-wrap font-sans text-sm leading-7 text-black/80">{selected.content_markdown}</pre></div></div>}
    </div>
  )
}
