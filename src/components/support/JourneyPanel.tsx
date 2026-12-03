import { useState } from 'react'
import { CheckCircle2, GitBranch, Lock, Plus, ShieldCheck } from 'lucide-react'
import { upsertSupportJourneyStage, type SupportCase, type SupportConfig } from '../../lib/support'

interface Props {
  businessId: string
  config: SupportConfig | null
  cases: SupportCase[]
  role: string | null
  busy: boolean
  onRefresh: () => void
  onError: (message: string) => void
}

export default function JourneyPanel({ businessId, config, cases, role, busy, onRefresh, onError }: Props) {
  const canConfigure = ['owner', 'admin'].includes(role ?? '')
  const stages = config?.journey_stages ?? []
  const [open, setOpen] = useState(false)
  const [key, setKey] = useState('')
  const [label, setLabel] = useState('')
  const [ownerRole, setOwnerRole] = useState('staff')
  const [requiresApproval, setRequiresApproval] = useState(false)
  const [terminal, setTerminal] = useState(false)
  const [sortOrder, setSortOrder] = useState(stages.length)

  async function save() {
    if (!key.trim()) {
      onError('A stage key is required.')
      return
    }
    const result = await upsertSupportJourneyStage(
      businessId, key.trim(), label.trim() || key.trim(), sortOrder, ownerRole, requiresApproval, terminal,
    )
    if (!result.ok) {
      onError(result.error ?? 'The stage could not be saved.')
      return
    }
    setOpen(false)
    setKey('')
    setLabel('')
    setOwnerRole('staff')
    setRequiresApproval(false)
    setTerminal(false)
    setSortOrder(stages.length + 1)
    onRefresh()
  }

  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-start justify-between gap-2">
        <div>
          <h2 className="text-lg font-semibold text-[var(--av-text)]">Customer journey</h2>
          <p className="text-sm text-[var(--av-text-secondary)]">
            The resolution workflow every case follows. A stage marked “needs approval” is consequential and cannot be completed by staff.
          </p>
        </div>
        {canConfigure && (
          <button
            type="button"
            onClick={() => setOpen((value) => !value)}
            className="inline-flex items-center gap-2 rounded-xl border border-[var(--av-border)] px-3 py-2 text-sm font-medium text-[var(--av-text)]"
          >
            <Plus size={15} aria-hidden="true" /> Stage
          </button>
        )}
      </div>

      {open && canConfigure && (
        <div className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-[var(--av-support-row-pad)]">
          <div className="grid gap-3 sm:grid-cols-2">
            <label className="text-xs text-[var(--av-text-muted)]">
              Key
              <input value={key} onChange={(event) => setKey(event.target.value)} placeholder="e.g. quality_check" className="mt-1 w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" />
            </label>
            <label className="text-xs text-[var(--av-text-muted)]">
              Label
              <input value={label} onChange={(event) => setLabel(event.target.value)} placeholder="Quality check" className="mt-1 w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" />
            </label>
            <label className="text-xs text-[var(--av-text-muted)]">
              Owner role
              <select value={ownerRole} onChange={(event) => setOwnerRole(event.target.value)} className="mt-1 w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm">
                {['owner', 'admin', 'manager', 'team_lead', 'staff'].map((value) => <option key={value} value={value}>{value}</option>)}
              </select>
            </label>
            <label className="text-xs text-[var(--av-text-muted)]">
              Order
              <input type="number" value={sortOrder} onChange={(event) => setSortOrder(Number(event.target.value))} className="mt-1 w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" />
            </label>
          </div>
          <div className="mt-3 flex flex-wrap gap-4 text-xs text-[var(--av-text-secondary)]">
            <label className="inline-flex items-center gap-1.5">
              <input type="checkbox" checked={requiresApproval} onChange={(event) => setRequiresApproval(event.target.checked)} />
              Needs manager approval
            </label>
            <label className="inline-flex items-center gap-1.5">
              <input type="checkbox" checked={terminal} onChange={(event) => setTerminal(event.target.checked)} />
              Terminal stage
            </label>
          </div>
          <div className="mt-3 flex gap-2">
            <button type="button" onClick={() => void save()} disabled={busy} className="rounded-lg bg-[var(--av-primary)] px-3 py-1.5 text-xs font-medium text-white disabled:opacity-50">Save stage</button>
            <button type="button" onClick={() => setOpen(false)} className="rounded-lg border border-[var(--av-border)] px-3 py-1.5 text-xs">Cancel</button>
          </div>
        </div>
      )}

      {stages.length === 0 ? (
        <p className="rounded-2xl border border-dashed border-[var(--av-border)] p-6 text-sm text-[var(--av-text-muted)]">
          No journey stages configured yet. The defaults are created the first time a case is opened.
        </p>
      ) : (
        <div className="grid gap-3 md:grid-cols-2 xl:grid-cols-4">
          {stages.map((stage, index) => {
            const stageCases = cases.filter((item) => item.journey_stage_key === stage.stage_key)
            return (
              <section key={stage.id} className="rounded-2xl bg-[var(--av-surface)] p-[var(--av-support-row-pad)] shadow-[var(--av-shadow-sm)]">
                <div className="flex items-center justify-between gap-2">
                  <span className="inline-flex h-7 w-7 items-center justify-center rounded-full bg-[var(--av-primary-soft)] text-xs font-semibold text-[var(--av-primary)]">
                    {index + 1}
                  </span>
                  <div className="flex items-center gap-1">
                    {stage.requires_approval && (
                      <span title="Needs manager approval" className="inline-flex items-center gap-1 rounded-full bg-[var(--av-warning-soft)] px-2 py-0.5 text-[10px] text-[var(--av-warning)]">
                        <Lock size={9} aria-hidden="true" /> Approval
                      </span>
                    )}
                    {stage.is_terminal && (
                      <span className="inline-flex items-center gap-1 rounded-full bg-[var(--av-success-soft)] px-2 py-0.5 text-[10px] text-[var(--av-success)]">
                        <CheckCircle2 size={9} aria-hidden="true" /> Terminal
                      </span>
                    )}
                  </div>
                </div>
                <h3 className="mt-2 text-sm font-semibold text-[var(--av-text)]">{stage.label}</h3>
                <p className="text-[11px] text-[var(--av-text-muted)]">Owner: {stage.owner_role} · {stage.stage_key}</p>
                <p className="mt-2 text-xs text-[var(--av-text-secondary)]">
                  {stageCases.length === 0 ? 'No case is here.' : `${stageCases.length} case${stageCases.length === 1 ? '' : 's'}`}
                </p>
                {stageCases.length > 0 && (
                  <ul className="mt-2 space-y-1">
                    {stageCases.slice(0, 4).map((item) => (
                      <li key={item.id} className="truncate text-[11px] text-[var(--av-text-secondary)]">· {item.subject}</li>
                    ))}
                  </ul>
                )}
              </section>
            )
          })}
        </div>
      )}

      <div className="rounded-2xl bg-[var(--av-surface-2)] p-[var(--av-support-row-pad)] text-xs text-[var(--av-text-secondary)]">
        <p className="inline-flex items-center gap-1.5 font-medium text-[var(--av-text)]">
          <ShieldCheck size={14} aria-hidden="true" /> Why approval exists
        </p>
        <p className="mt-1">
          The journey is not a progress bar. A stage with approval is a real control: staff can do the work, but an owner, admin or manager must approve the consequential step. The approval is recorded with the actor and timestamp.
        </p>
        <p className="mt-2 inline-flex items-center gap-1.5">
          <GitBranch size={13} aria-hidden="true" /> Each case keeps its own step instances, so two cases can be at different stages without sharing state.
        </p>
      </div>
    </div>
  )
}
