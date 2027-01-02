import { useCallback, useEffect, useState } from 'react'
import { supabase } from '../../lib/supabase'

type Lead = { id: string; name: string; email: string; message: string; source: string; created_at: string }

export default function PlatformLeadsPanel() {
  const [leads, setLeads] = useState<Lead[] | null>(null)
  const [error, setError] = useState('')
  const [loading, setLoading] = useState(false)

  const load = useCallback(async () => {
    setLoading(true)
    setError('')
    try {
      const { data, error: rpcError } = await supabase.rpc('riverways_list_platform_leads')
      if (rpcError) {
        setError('Unable to load website leads. Please try again.')
        setLeads(null)
      } else if (!data?.authorized) {
        setError('You are not authorized to view website leads.')
        setLeads(null)
      } else {
        setLeads((data.leads ?? []) as Lead[])
      }
    } catch {
      setError('Unable to load website leads. Check your connection and try again.')
      setLeads(null)
    } finally {
      setLoading(false)
    }
  }, [])

  useEffect(() => { void load() }, [load])

  return (
    <section className="rounded-2xl border border-white/10 bg-white/[0.04] p-6 text-white">
      <div className="flex items-center justify-between gap-3">
        <div>
          <h2 className="text-xl font-semibold">Website leads</h2>
          <p className="mt-1 text-sm text-slate-400">Messages submitted through the public contact form.</p>
        </div>
        <button type="button" onClick={() => void load()} disabled={loading}
          className="rounded-lg border border-white/10 px-3 py-2 text-sm disabled:opacity-50">
          {loading ? 'Refreshing…' : 'Refresh'}
        </button>
      </div>
      {error && <p role="alert" className="mt-4 text-sm text-red-300">{error}</p>}
      {!error && !leads && <p className="mt-4 text-sm text-slate-400">Loading leads…</p>}
      {leads?.length === 0 && <p className="mt-4 text-sm text-slate-400">No leads yet.</p>}
      <ul className="mt-4 divide-y divide-white/10">
        {leads?.map((lead) => (
          <li key={lead.id} className="py-4 text-sm">
            <p className="font-medium">{lead.name} · <a className="underline" href={`mailto:${lead.email}`}>{lead.email}</a></p>
            <p className="mt-1 whitespace-pre-wrap break-words text-slate-300">{lead.message}</p>
            <p className="mt-1 text-slate-500">{lead.source} · {new Date(lead.created_at).toLocaleString()}</p>
          </li>
        ))}
      </ul>
    </section>
  )
}
