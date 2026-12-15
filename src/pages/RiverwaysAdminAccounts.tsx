import { useEffect, useState } from 'react'
import { Search, ShieldCheck, UserCog, RefreshCw, Info } from 'lucide-react'
import { supabase } from '../lib/supabase'

const TYPES = ['owner','admin','manager','staff','sales','marketing','finance','operations','viewer'] as const

type UserRow = { id: string; email: string | null; created_at: string; account_type: string | null }

export default function RiverwaysAdminAccounts() {
  const [users, setUsers] = useState<UserRow[]>([])
  const [q, setQ] = useState('')
  const [loading, setLoading] = useState(true)
  const [saving, setSaving] = useState<string | null>(null)
  const [error, setError] = useState('')

  async function load() {
    setLoading(true); setError('')
    try {
      const { data, error } = await supabase.rpc('riverways_admin_list_accounts', { p_search: q || null })
      if (error) throw error
      setUsers((data ?? []) as UserRow[])
    } catch (e) { setError(e instanceof Error ? e.message : 'Unable to load accounts') }
    finally { setLoading(false) }
  }

  async function assign(userId: string, type: string) {
    setSaving(userId); setError('')
    try {
      const { data, error } = await supabase.rpc('riverways_assign_account_type', { p_user_id: userId, p_account_type: type })
      if (error) throw error
      if (data !== true) throw new Error('The operational label was not changed. Confirm your platform access and try again.')
      await load()
    } catch (e) { setError(e instanceof Error ? e.message : 'Unable to update operational label') }
    finally { setSaving(null) }
  }

  useEffect(() => { void load() }, [])

  return <section className="rounded-2xl border border-white/10 bg-white/[0.04] p-6 text-white">
    <div className="flex flex-wrap items-center justify-between gap-3"><div><p className="text-xs uppercase tracking-[0.2em] text-slate-400">Platform directory</p><h2 className="mt-1 text-xl font-semibold">Account Management</h2><p className="mt-1 text-sm text-slate-400">Find accounts and manage their operational labels.</p></div><button onClick={() => void load()} className="inline-flex items-center gap-2 rounded-lg border border-white/10 px-3 py-2 text-sm"><RefreshCw size={15}/> Refresh</button></div>
    <div role="note" className="mt-4 flex items-start gap-3 rounded-xl border border-sky-300/20 bg-sky-300/[0.07] p-3 text-sm text-sky-100">
      <Info size={18} className="mt-0.5 shrink-0" aria-hidden="true"/>
      <p><strong>Important:</strong> these labels are operational metadata only. Labels such as “owner”, “admin” or “finance” do not grant platform permissions or customer-organization access. Platform access must be granted separately through the server-enforced permission system.</p>
    </div>
    <div className="mt-5 flex items-center gap-2 rounded-xl border border-white/10 bg-black/10 px-3 py-2"><Search size={16} className="text-slate-500"/><input value={q} onChange={e => setQ(e.target.value)} onKeyDown={e => { if (e.key === 'Enter') void load() }} placeholder="Search by email" aria-label="Search accounts by email" className="w-full bg-transparent text-sm outline-none placeholder:text-slate-500"/></div>
    {error && <div role="alert" className="mt-4 rounded-xl border border-red-400/20 bg-red-400/10 p-3 text-sm text-red-200">{error}</div>}
    {loading ? <div className="py-10 text-center text-sm text-slate-400" role="status">Loading accounts…</div> : <div className="mt-5 overflow-x-auto"><table className="w-full text-left text-sm"><thead className="text-slate-500"><tr><th scope="col" className="pb-3">Account</th><th scope="col" className="pb-3">Operational label (not permissions)</th><th scope="col" className="pb-3">Change label</th></tr></thead><tbody>{users.map(u => <tr key={u.id} className="border-t border-white/10"><td className="py-4"><div className="flex items-center gap-2"><ShieldCheck size={16} className="text-slate-400" aria-hidden="true"/><span>{u.email ?? u.id}</span></div></td><td className="py-4 text-slate-400">{u.account_type ?? 'Unassigned'}</td><td className="py-4"><label className="sr-only" htmlFor={`account-label-${u.id}`}>Operational label for {u.email ?? u.id}</label><select id={`account-label-${u.id}`} disabled={saving === u.id} value={u.account_type ?? ''} onChange={e => void assign(u.id, e.target.value)} className="rounded-lg border border-white/10 bg-slate-900 px-3 py-2"><option value="" disabled>Choose label</option>{TYPES.map(t => <option key={t} value={t}>{t}</option>)}</select>{saving === u.id && <UserCog className="ml-2 inline text-slate-400" size={16} aria-label="Saving label"/>}</td></tr>)}</tbody></table>{users.length === 0 && <div className="py-10 text-center text-sm text-slate-500">No accounts found.</div>}</div>}
  </section>
}
