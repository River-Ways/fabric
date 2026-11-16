import { useState } from 'react'
import { Link } from 'react-router-dom'
import { ShieldCheck, CheckCircle2, AlertTriangle } from 'lucide-react'
import { supabase } from '../lib/supabase'

type Category = 'account_security' | 'data_exposure' | 'authorization' | 'availability' | 'other'

export default function SecurityReport() {
  const [values, setValues] = useState({ reporter_name: '', reporter_email: '', category: 'other' as Category, title: '', description: '', affected_url: '', reproduction_steps: '', company_website: '' })
  const [busy, setBusy] = useState(false)
  const [receipt, setReceipt] = useState('')
  const [error, setError] = useState('')

  const update = (key: keyof typeof values, value: string) => setValues(current => ({ ...current, [key]: value }))
  const submit = async (event: React.FormEvent) => {
    event.preventDefault()
    setBusy(true); setError(''); setReceipt('')
    try {
      const { data, error: invokeError } = await supabase.functions.invoke('submit-security-report', { body: values })
      if (invokeError) throw invokeError
      if (!data?.receipt_id) throw new Error('The report could not be confirmed as saved.')
      setReceipt(data.receipt_id)
      setValues({ reporter_name: '', reporter_email: '', category: 'other', title: '', description: '', affected_url: '', reproduction_steps: '', company_website: '' })
    } catch (e) {
      setError(e instanceof Error ? e.message : 'Reporting is temporarily unavailable. Please try again later.')
    } finally { setBusy(false) }
  }

  const field = 'mt-1 w-full rounded-xl border border-slate-300 bg-white px-3 py-2.5 text-slate-900 outline-none focus:border-slate-700 focus:ring-2 focus:ring-slate-200'
  return <main className="min-h-screen bg-slate-50 px-4 py-12 text-slate-900">
    <div className="mx-auto max-w-2xl">
      <Link to="/security" className="text-sm text-slate-600 hover:text-slate-950">← Avenize Security</Link>
      <div className="mt-6 rounded-3xl border border-slate-200 bg-white p-6 shadow-sm sm:p-9">
        <ShieldCheck size={30} className="text-slate-800" />
        <p className="mt-4 text-xs font-semibold uppercase tracking-[0.2em] text-slate-500">Coordinated vulnerability disclosure</p>
        <h1 className="mt-2 text-3xl font-semibold tracking-tight">Report a security issue</h1>
        <p className="mt-3 text-sm leading-6 text-slate-600">Use this form to report a suspected vulnerability affecting Avenize. Please include enough detail for our authorized security operators to reproduce it safely. Do not include passwords, access tokens, payment data, or other people’s personal information.</p>
        <div className="mt-5 rounded-xl bg-amber-50 p-4 text-sm leading-6 text-amber-900"><strong>Safe-harbour boundary:</strong> do not access, alter, download or disclose another person’s data; disrupt services; perform social engineering; or run destructive, automated or high-volume tests. No file attachments are accepted.</div>
        {receipt ? <div className="mt-6 rounded-xl border border-emerald-200 bg-emerald-50 p-4" role="status"><CheckCircle2 className="mb-2 text-emerald-700" /><h2 className="font-semibold text-emerald-900">Report received</h2><p className="mt-1 text-sm text-emerald-800">Keep this private receipt ID for your records:</p><code className="mt-2 block break-all text-sm text-emerald-950">{receipt}</code><p className="mt-2 text-xs text-emerald-800">This ID is a receipt only; a public status lookup is not provided.</p></div> :
        <form className="mt-7 space-y-4" onSubmit={submit}>
          <div className="grid gap-4 sm:grid-cols-2">
            <label className="block text-sm font-medium">Your name<input required maxLength={120} autoComplete="name" className={field} value={values.reporter_name} onChange={e => update('reporter_name',e.target.value)} /></label>
            <label className="block text-sm font-medium">Email address<input required type="email" maxLength={254} autoComplete="email" className={field} value={values.reporter_email} onChange={e => update('reporter_email',e.target.value)} /></label>
          </div>
          <label className="block text-sm font-medium">Issue category<select className={field} value={values.category} onChange={e => update('category',e.target.value)}><option value="other">Other</option><option value="account_security">Account security</option><option value="data_exposure">Data exposure</option><option value="authorization">Authorization / access control</option><option value="availability">Availability</option></select></label>
          <label className="block text-sm font-medium">Short title<input required minLength={8} maxLength={180} className={field} value={values.title} onChange={e => update('title',e.target.value)} /></label>
          <label className="block text-sm font-medium">What did you find?<textarea required minLength={30} maxLength={12000} rows={6} className={field} value={values.description} onChange={e => update('description',e.target.value)} /></label>
          <label className="block text-sm font-medium">Affected Avenize URL (optional)<input type="url" maxLength={2048} className={field} value={values.affected_url} onChange={e => update('affected_url',e.target.value)} /></label>
          <label className="block text-sm font-medium">Reproduction steps (optional)<textarea maxLength={6000} rows={4} className={field} value={values.reproduction_steps} onChange={e => update('reproduction_steps',e.target.value)} /></label>
          <label aria-hidden="true" className="absolute -left-[10000px] top-auto h-px w-px overflow-hidden">Company website<input tabIndex={-1} autoComplete="off" value={values.company_website} onChange={e => update('company_website',e.target.value)} /></label>
          {error && <p role="alert" className="flex items-start gap-2 rounded-xl bg-red-50 p-3 text-sm text-red-800"><AlertTriangle size={18} />{error}</p>}
          <button disabled={busy} className="w-full rounded-xl bg-slate-950 px-5 py-3 font-semibold text-white disabled:opacity-50">{busy ? 'Submitting securely…' : 'Submit security report'}</button>
          <p className="text-xs leading-5 text-slate-500">Submissions are stored in a restricted security-report system operated by River Ways. Ordinary Avenize tenant users and administrators cannot view reports. Do not submit confidential data beyond what is needed to explain the issue.</p>
        </form>}
      </div>
    </div>
  </main>
}
