import { useEffect, useState } from 'react'
import { Mail, RefreshCw, Inbox } from 'lucide-react'
import { supabase } from '../../lib/supabase'

interface MarketingLead {
  id: string
  full_name: string
  company_name: string | null
  email: string
  phone: string | null
  message: string | null
  interested_in: string | null
  source: string | null
  status: string | null
  marketing_opt_in: boolean | null
  created_at: string
}

const WINDOWS = [7, 30, 90]

export default function MarketingLeadsPanel() {
  const [days, setDays] = useState(30)
  const [leads, setLeads] = useState<MarketingLead[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [reloadToken, setReloadToken] = useState(0)

  useEffect(() => {
    let cancelled = false

    async function load() {
      setLoading(true)
      setError(null)
      try {
        const { data, error: rpcError } = await supabase.rpc('platform_marketing_leads', {
          p_days: days,
          p_limit: 200,
        })
        if (cancelled) return
        if (rpcError) {
          // A non-admin caller gets an empty result rather than an error, so an
          // error here means the intake migration is not deployed yet.
          setError(rpcError.message)
          setLeads([])
        } else {
          setLeads((data ?? []) as MarketingLead[])
        }
      } catch (loadError) {
        if (!cancelled) {
          setError(loadError instanceof Error ? loadError.message : 'Unable to load enquiries')
          setLeads([])
        }
      } finally {
        if (!cancelled) setLoading(false)
      }
    }

    load()
    return () => { cancelled = true }
  }, [days, reloadToken])

  return (
    <section className="rounded-2xl border border-white/10 bg-white/[0.03] p-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h2 className="flex items-center gap-2 text-lg font-medium">
            <Inbox size={18} /> Marketing enquiries
          </h2>
          <p className="mt-1 text-sm text-slate-400">
            Public form submissions with no destination business. Route them by setting
            <code className="mx-1 rounded bg-white/10 px-1">platform_lead_routing.destination_business_id</code>
            so they land in a workspace inbox instead.
          </p>
        </div>
        <div className="flex items-center gap-2">
          {WINDOWS.map(w => (
            <button
              key={w}
              onClick={() => setDays(w)}
              className={`rounded-lg px-3 py-1.5 text-xs font-medium transition ${
                days === w ? 'bg-white/15 text-white' : 'text-slate-400 hover:bg-white/10'
              }`}
            >
              {w}d
            </button>
          ))}
          <button
            onClick={() => setReloadToken(t => t + 1)}
            className="rounded-lg p-2 text-slate-400 transition hover:bg-white/10"
            aria-label="Refresh enquiries"
          >
            <RefreshCw size={16} />
          </button>
        </div>
      </div>

      {loading && <p className="mt-6 text-sm text-slate-400">Loading enquiries…</p>}

      {!loading && error && (
        <p role="alert" className="mt-6 rounded-xl border border-amber-400/30 bg-amber-400/10 px-4 py-3 text-sm text-amber-200">
          Could not read enquiries: {error}. The public lead intake migration may not be applied yet.
        </p>
      )}

      {!loading && !error && leads.length === 0 && (
        <p className="mt-6 text-sm text-slate-400">
          No unrouted enquiries in the last {days} days. Every submission through the public form appears here
          until a destination business is configured.
        </p>
      )}

      {!loading && !error && leads.length > 0 && (
        <div className="mt-6 overflow-x-auto">
          <table className="w-full min-w-[720px] text-left text-sm">
            <thead className="text-xs uppercase tracking-wide text-slate-500">
              <tr>
                <th className="pb-3 pr-4">Received</th>
                <th className="pb-3 pr-4">Name</th>
                <th className="pb-3 pr-4">Company</th>
                <th className="pb-3 pr-4">Contact</th>
                <th className="pb-3 pr-4">Interest</th>
                <th className="pb-3 pr-4">Source</th>
                <th className="pb-3 pr-4">Consent</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-white/5">
              {leads.map(lead => (
                <tr key={lead.id} className="align-top">
                  <td className="py-3 pr-4 text-slate-400">
                    {new Date(lead.created_at).toLocaleString()}
                  </td>
                  <td className="py-3 pr-4">
                    <div className="font-medium">{lead.full_name}</div>
                    {lead.message && <div className="mt-1 max-w-md text-xs text-slate-400">{lead.message}</div>}
                  </td>
                  <td className="py-3 pr-4 text-slate-300">{lead.company_name || '—'}</td>
                  <td className="py-3 pr-4">
                    <a href={`mailto:${lead.email}`} className="inline-flex items-center gap-1 text-sky-300 hover:underline">
                      <Mail size={13} /> {lead.email}
                    </a>
                    {lead.phone && <div className="text-xs text-slate-400">{lead.phone}</div>}
                  </td>
                  <td className="py-3 pr-4 text-slate-300">{lead.interested_in || '—'}</td>
                  <td className="py-3 pr-4 text-slate-300">{lead.source || 'website'}</td>
                  <td className="py-3 pr-4">
                    <span className={`rounded-full px-2 py-0.5 text-xs ${
                      lead.marketing_opt_in
                        ? 'bg-emerald-400/10 text-emerald-300'
                        : 'bg-white/5 text-slate-400'
                    }`}>
                      {lead.marketing_opt_in ? 'opted in' : 'enquiry only'}
                    </span>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </section>
  )
}
