import { useCallback, useEffect, useState } from 'react'
import { RefreshCw, AlertTriangle, Users } from 'lucide-react'
import { supabase } from '../../lib/supabase'

type PlatformLead = {
  id: string
  full_name: string
  company_name: string | null
  email: string | null
  phone: string | null
  message: string | null
  interested_in: string | null
  source: string | null
  status: string | null
  created_at: string | null
}

function formatDate(value: string | null) {
  if (!value) return 'Date unavailable'
  const date = new Date(value)
  return Number.isNaN(date.getTime()) ? 'Date unavailable' : new Intl.DateTimeFormat(undefined, {
    dateStyle: 'medium',
    timeStyle: 'short',
  }).format(date)
}

export default function PlatformLeadsPanel() {
  const [leads, setLeads] = useState<PlatformLead[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)

  const load = useCallback(async () => {
    setLoading(true)
    setError(null)
    try {
      const { data, error: queryError } = await supabase
        .from('leads')
        .select('id, full_name, company_name, email, phone, message, interested_in, source, status, created_at')
        .is('business_id', null)
        .order('created_at', { ascending: false })
        .limit(100)
      if (queryError) throw queryError
      setLeads(Array.isArray(data) ? data as PlatformLead[] : [])
    } catch (e) {
      setError(e instanceof Error ? e.message : 'Unable to load platform leads')
    } finally {
      setLoading(false)
    }
  }, [])

  useEffect(() => { void load() }, [load])

  return (
    <section className="space-y-4">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h2 className="text-lg font-semibold text-white">Platform leads</h2>
          <p className="mt-1 text-sm text-slate-400">Website and contact-form enquiries not assigned to a customer business.</p>
        </div>
        <button onClick={() => void load()} disabled={loading}
          className="inline-flex items-center gap-2 rounded-lg border border-white/10 px-3 py-2 text-sm text-slate-200 disabled:opacity-50">
          <RefreshCw size={15} className={loading ? 'animate-spin' : ''} /> Refresh
        </button>
      </div>

      {error && (
        <div role="alert" className="flex items-start gap-3 rounded-xl border border-red-400/20 bg-red-400/5 p-4 text-sm text-red-200">
          <AlertTriangle size={18} className="mt-0.5 shrink-0" />
          <div><p>Platform leads could not be loaded.</p><p className="mt-1 text-red-200/70">{error}</p></div>
        </div>
      )}

      {loading ? (
        <div className="rounded-xl border border-white/10 p-8 text-center text-sm text-slate-400">Loading platform leads…</div>
      ) : !error && leads.length === 0 ? (
        <div className="rounded-xl border border-white/10 p-8 text-center">
          <Users size={24} className="mx-auto mb-2 text-slate-500" />
          <p className="text-sm text-slate-300">No platform leads yet.</p>
        </div>
      ) : (
        <div className="space-y-3">
          <p className="text-xs text-slate-500">Showing the latest {leads.length} platform leads.</p>
          {leads.map(lead => (
            <article key={lead.id} className="rounded-xl border border-white/10 bg-white/[0.03] p-4">
              <div className="flex flex-wrap items-start justify-between gap-3">
                <div className="min-w-0">
                  <h3 className="font-medium text-white">{lead.full_name}</h3>
                  <p className="mt-0.5 text-sm text-slate-400">{lead.company_name || 'Company not supplied'}</p>
                </div>
                <div className="flex flex-wrap gap-2 text-xs">
                  <span className="rounded-full border border-white/10 px-2.5 py-1 text-slate-300">Source: {lead.source || 'unknown'}</span>
                  <span className="rounded-full border border-white/10 px-2.5 py-1 text-slate-400">{lead.status || 'new'}</span>
                </div>
              </div>
              <div className="mt-3 flex flex-wrap gap-x-4 gap-y-1 text-sm text-slate-300">
                {lead.email && <span>{lead.email}</span>}
                {lead.phone && <span>{lead.phone}</span>}
                <span className="text-slate-500">{formatDate(lead.created_at)}</span>
              </div>
              {lead.interested_in && <p className="mt-2 text-xs text-slate-400">Interested in: {lead.interested_in}</p>}
              {lead.message && <p className="mt-3 whitespace-pre-wrap text-sm text-slate-300">{lead.message}</p>}
            </article>
          ))}
        </div>
      )}
    </section>
  )
}
