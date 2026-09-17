// Migration Pipeline — Import -> Map -> Clean -> Deduplicate -> Validate ->
// Reconcile -> Migrate -> Verify -> Activate (Doc1 §26). Bring data from
// spreadsheets, existing CRMs and accounting systems into Avenize safely.

import { useCallback, useEffect, useState } from 'react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useToast } from '../components/Toast'
import { AsyncState, InlineSpinner, OperationProgress } from '../components/AsyncState'
import EmptyState from '../components/EmptyState'
import { Database, ArrowRight, Check, Upload, Plus } from 'lucide-react'

const STAGES = ['import','map','clean','dedup','validate','reconcile','migrate','verify','activate'] as const

type MigrationJob = {
  id: string
  source_system: string
  target_entity_type: string
  stage: string
  status: string
  created_at: string
}

export default function MigrationPipeline() {
  const { staff } = useAuth()
  const { showToast } = useToast()
  const bid = staff?.business_id
  const [jobs, setJobs] = useState<MigrationJob[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<Error | null>(null)
  const [refreshing, setRefreshing] = useState(false)
  const [creating, setCreating] = useState(false)
  const [advancingJobId, setAdvancingJobId] = useState<string | null>(null)
  const [form, setForm] = useState({ source_system: 'csv', target_entity_type: 'customers' })

  const load = useCallback(async (initial = false) => {
    if (!bid) {
      setJobs([])
      setLoading(false)
      return
    }

    if (initial) setLoading(true)
    else setRefreshing(true)
    setLoadError(null)

    try {
      const { data, error } = await supabase.from('migration_jobs').select('*')
        .eq('business_id', bid).order('created_at', { ascending: false })
      if (error) throw error
      setJobs((data ?? []) as MigrationJob[])
    } catch (err) {
      setLoadError(err instanceof Error ? err : new Error('We could not load migration jobs right now.'))
    } finally {
      setLoading(false)
      setRefreshing(false)
    }
  }, [bid])

  useEffect(() => {
    void load(true)
  }, [load])

  async function create() {
    if (!bid) return
    setCreating(true)
    try {
      const { error } = await supabase.from('migration_jobs').insert({
        business_id: bid,
        source_system: form.source_system,
        target_entity_type: form.target_entity_type,
        stage: 'import',
        status: 'pending',
      })
      if (error) throw error
      showToast('Migration job created', 'success')
      void load(false)
    } catch {
      showToast('Could not create job', 'error')
    } finally {
      setCreating(false)
    }
  }

  async function advance(jobId: string, nextStage: string) {
    setAdvancingJobId(jobId)
    try {
      const { error } = await supabase.rpc('advance_migration', { p_job_id: jobId, p_stage: nextStage })
      if (error) throw error
      showToast(`Advanced to ${nextStage}`, 'success')
      void load(false)
    } catch {
      showToast('Could not advance this migration', 'error')
    } finally {
      setAdvancingJobId(null)
    }
  }

  return (
    <div className="p-6 max-w-5xl mx-auto">
      <div className="mb-6">
        <div className="flex items-center justify-between gap-4">
          <h1 className="text-2xl font-bold text-[var(--av-text)] flex items-center gap-2">
            <Database size={24} className="text-[var(--av-primary)]" /> Migration Pipeline
          </h1>
          {refreshing && (
            <span className="text-xs text-[var(--av-text-muted)]"><InlineSpinner label="Updating" /></span>
          )}
        </div>
        <p className="text-sm text-[var(--av-text-secondary)] mt-1">
          Bring data in from spreadsheets, existing CRMs and accounting systems — staged and auditable so nothing corrupts your books.
        </p>
      </div>

      <div className="rounded-xl bg-white p-4 shadow-[var(--av-elevation-1)] mb-5">
        <h2 className="font-medium text-[var(--av-text)] mb-3 flex items-center gap-2"><Upload size={16} /> New migration job</h2>
        <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
          <select value={form.source_system} onChange={e => setForm({ ...form, source_system: e.target.value })}
            className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm bg-white">
            <option value="csv">CSV / Spreadsheet</option>
            <option value="quickbooks">QuickBooks</option>
            <option value="hubspot">HubSpot</option>
            <option value="spreadsheet">Excel</option>
            <option value="other">Other</option>
          </select>
          <select value={form.target_entity_type} onChange={e => setForm({ ...form, target_entity_type: e.target.value })}
            className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm bg-white">
            <option value="customers">Customers</option>
            <option value="invoices">Invoices</option>
            <option value="products">Products</option>
            <option value="staff">Staff</option>
            <option value="contacts">Contacts</option>
          </select>
        </div>
        <div className="flex justify-end mt-3">
          <button onClick={create} disabled={creating}
            className="flex items-center gap-2 px-4 py-2 bg-[var(--av-primary)] text-white rounded-lg text-sm font-medium disabled:opacity-50 active:scale-[0.98]">
            {creating ? <InlineSpinner label="Creating" /> : <><Plus /> Create job</>}
          </button>
        </div>
      </div>

      <AsyncState
        loading={loading}
        error={loadError}
        hasData={jobs.length > 0}
        loadingView={
          <div className="space-y-3" aria-hidden="true">
            <div className="rounded-xl bg-white p-4"><div className="grid grid-cols-3 gap-2">{[1,2,3].map(i => <div key={i} className="h-10 rounded-lg bg-[var(--av-surface-muted)] animate-pulse" />)}</div></div>
            {[1,2].map(i => <div key={i} className="rounded-xl bg-white p-5 space-y-4"><div className="h-5 w-48 rounded bg-[var(--av-surface-muted)] animate-pulse" /><div className="h-10 w-full rounded bg-[var(--av-surface-muted)] animate-pulse" /></div>)}
          </div>
        }
        emptyView={
          <EmptyState
            gamified
            milestone="Your first migration"
            title="No migration jobs yet"
            description="Bring your existing business data into Avenize in controlled stages."
            tip="Start with a CSV or spreadsheet, then move through mapping, cleaning, validation and activation."
          />
        }
        errorFallback="We could not load your migration jobs right now."
        onRetry={() => { void load(true) }}
      >
        <div className="space-y-3">
          {jobs.map(j => {
            const idx = STAGES.indexOf(j.stage as typeof STAGES[number])
            const safeIdx = idx < 0 ? 0 : idx
            const progress = (safeIdx / (STAGES.length - 1)) * 100
            const isAdvancing = advancingJobId === j.id

            return (
              <div key={j.id} className="rounded-xl bg-white p-4 shadow-[var(--av-elevation-1)]">
                <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-2 mb-4">
                  <div>
                    <span className="font-medium text-[var(--av-text)]">{j.source_system} → {j.target_entity_type}</span>
                    <span className="text-xs text-[var(--av-text-tertiary)] ml-2">{j.status}</span>
                  </div>
                  <span className="text-xs text-[var(--av-text-secondary)]">{new Date(j.created_at).toLocaleDateString()}</span>
                </div>

                <div className="mb-4">
                  <OperationProgress
                    value={progress}
                    label={`Stage ${safeIdx + 1} of ${STAGES.length} · ${STAGES[safeIdx]}`}
                    detail={safeIdx < STAGES.length - 1 ? `Next: ${STAGES[safeIdx + 1]}` : 'Pipeline complete'}
                  />
                </div>

                <div className="flex items-center gap-1 flex-wrap">
                  {STAGES.map((s, i) => (
                    <div key={s} className="flex items-center">
                      <div className={`px-2.5 py-1 rounded-lg text-xs font-medium ${i < safeIdx ? 'bg-[var(--av-success)]/15 text-[var(--av-success)]' : i === safeIdx ? 'bg-[var(--av-primary)] text-white' : 'bg-[var(--av-surface-2)] text-[var(--av-text-tertiary)]'}`}>
                        {i < safeIdx ? <Check size={12} className="inline" /> : null} {s}
                      </div>
                      {i < STAGES.length - 1 && <ArrowRight size={12} className="text-[var(--av-text-tertiary)] mx-0.5" />}
                    </div>
                  ))}
                </div>

                {safeIdx < STAGES.length - 1 && j.status !== 'failed' && (
                  <div className="flex justify-end mt-3">
                    <button onClick={() => void advance(j.id, STAGES[safeIdx + 1])} disabled={isAdvancing}
                      className="flex items-center gap-1.5 px-3 py-1.5 text-sm bg-[var(--av-primary-soft)] text-[var(--av-primary)] rounded-lg font-medium hover:bg-[var(--av-primary)] hover:text-white transition disabled:opacity-60 active:scale-[0.98]">
                      {isAdvancing ? <InlineSpinner label="Advancing" /> : <>Advance to {STAGES[safeIdx + 1]} <ArrowRight size={14} /></>}
                    </button>
                  </div>
                )}
              </div>
            )
          })}
        </div>
      </AsyncState>
    </div>
  )
}
