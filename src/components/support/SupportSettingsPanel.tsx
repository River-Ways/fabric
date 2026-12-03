import { useState } from 'react'
import { Plus, Save, Trash2 } from 'lucide-react'
import {
  deleteSupportStatus, upsertSupportPriority, upsertSupportSlaPolicy, upsertSupportStatus,
  type SupportConfig, type SupportStatusCategory,
} from '../../lib/support'

interface Props {
  businessId: string
  config: SupportConfig | null
  role: string | null
  busy: boolean
  onRefresh: () => void
  onError: (message: string) => void
  onSuccess: (message: string) => void
}

export default function SupportSettingsPanel({
  businessId, config, role, busy, onRefresh, onError, onSuccess,
}: Props) {
  const canConfigure = ['owner', 'admin'].includes(role ?? '')
  const [statusForm, setStatusForm] = useState({
    key: '', label: '', sort: 0, category: 'open' as SupportStatusCategory, terminal: false, isDefault: false,
  })
  const [priorityForm, setPriorityForm] = useState({ key: '', label: '', weight: 0, isDefault: false })
  const [slaForm, setSlaForm] = useState({
    name: '', priority: '', firstResponse: 60, resolution: 480, isDefault: false,
  })

  async function saveStatus() {
    const result = await upsertSupportStatus(
      businessId, statusForm.key, statusForm.label, statusForm.sort, statusForm.category,
      statusForm.terminal, statusForm.isDefault,
    )
    if (!result.ok) { onError(result.error ?? 'The status could not be saved.'); return }
    onSuccess('Status saved.')
    setStatusForm({ key: '', label: '', sort: 0, category: 'open', terminal: false, isDefault: false })
    onRefresh()
  }

  async function savePriority() {
    const result = await upsertSupportPriority(
      businessId, priorityForm.key, priorityForm.label, priorityForm.weight, priorityForm.isDefault,
    )
    if (!result.ok) { onError(result.error ?? 'The priority could not be saved.'); return }
    onSuccess('Priority saved.')
    setPriorityForm({ key: '', label: '', weight: 0, isDefault: false })
    onRefresh()
  }

  async function saveSla() {
    const result = await upsertSupportSlaPolicy(
      businessId, slaForm.name, slaForm.priority || null, slaForm.firstResponse, slaForm.resolution, slaForm.isDefault,
    )
    if (!result.ok) { onError(result.error ?? 'The SLA policy could not be saved.'); return }
    onSuccess('SLA policy saved.')
    setSlaForm({ name: '', priority: '', firstResponse: 60, resolution: 480, isDefault: false })
    onRefresh()
  }

  if (!config) {
    return <p className="rounded-2xl border border-dashed border-[var(--av-border)] p-6 text-sm text-[var(--av-text-muted)]">Configuration is not available yet.</p>
  }

  return (
    <div className="space-y-6">
      <div>
        <h2 className="text-lg font-semibold text-[var(--av-text)]">Case configuration</h2>
        <p className="text-sm text-[var(--av-text-secondary)]">
          Statuses, priorities and SLA clocks are workspace configuration, not hard-coded screens. Only an owner or admin can change them.
        </p>
      </div>

      <section className="rounded-2xl bg-[var(--av-surface)] p-[var(--av-support-row-pad)] shadow-[var(--av-shadow-sm)]">
        <h3 className="text-sm font-semibold text-[var(--av-text)]">Statuses</h3>
        <div className="mt-3 overflow-x-auto">
          <table className="w-full text-left text-xs">
            <thead className="text-[var(--av-text-muted)]">
              <tr>
                <th className="pb-2 font-medium">Label</th>
                <th className="pb-2 font-medium">Key</th>
                <th className="pb-2 font-medium">Category</th>
                <th className="pb-2 font-medium">Order</th>
                <th className="pb-2 font-medium">Default</th>
                <th className="pb-2 font-medium">Terminal</th>
                <th className="pb-2" />
              </tr>
            </thead>
            <tbody>
              {config.statuses.map((status) => (
                <tr key={status.id} className="border-t border-[var(--av-border)]">
                  <td className="py-2 text-[var(--av-text)]">{status.label}</td>
                  <td className="py-2 font-mono text-[11px]">{status.key}</td>
                  <td className="py-2">{status.category}</td>
                  <td className="py-2">{status.sort_order}</td>
                  <td className="py-2">{status.is_default ? 'Yes' : '—'}</td>
                  <td className="py-2">{status.is_terminal ? 'Yes' : '—'}</td>
                  <td className="py-2 text-right">
                    {canConfigure && !status.is_default && (
                      <button
                        type="button"
                        onClick={async () => {
                          const result = await deleteSupportStatus(businessId, status.key)
                          if (!result.ok) { onError(result.error ?? 'The status could not be deleted.'); return }
                          onSuccess('Status deleted.')
                          onRefresh()
                        }}
                        className="rounded-lg p-1 text-[var(--av-text-muted)] hover:bg-[var(--av-surface-2)]"
                        aria-label={`Delete status ${status.label}`}
                      >
                        <Trash2 size={13} aria-hidden="true" />
                      </button>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>

        {canConfigure && (
          <div className="mt-4 grid gap-2 sm:grid-cols-3 lg:grid-cols-6">
            <input value={statusForm.key} onChange={(event) => setStatusForm({ ...statusForm, key: event.target.value })} placeholder="key" className="rounded-lg border border-[var(--av-border)] px-2 py-1.5 text-xs" />
            <input value={statusForm.label} onChange={(event) => setStatusForm({ ...statusForm, label: event.target.value })} placeholder="Label" className="rounded-lg border border-[var(--av-border)] px-2 py-1.5 text-xs" />
            <select value={statusForm.category} onChange={(event) => setStatusForm({ ...statusForm, category: event.target.value as SupportStatusCategory })} className="rounded-lg border border-[var(--av-border)] px-2 py-1.5 text-xs">
              {['open', 'active', 'waiting', 'resolved', 'closed'].map((value) => <option key={value} value={value}>{value}</option>)}
            </select>
            <input type="number" value={statusForm.sort} onChange={(event) => setStatusForm({ ...statusForm, sort: Number(event.target.value) })} className="rounded-lg border border-[var(--av-border)] px-2 py-1.5 text-xs" aria-label="Sort order" />
            <label className="inline-flex items-center gap-1 text-xs"><input type="checkbox" checked={statusForm.isDefault} onChange={(event) => setStatusForm({ ...statusForm, isDefault: event.target.checked })} /> Default</label>
            <button type="button" onClick={() => void saveStatus()} disabled={busy} className="inline-flex items-center justify-center gap-1 rounded-lg bg-[var(--av-primary)] px-3 py-1.5 text-xs font-medium text-white disabled:opacity-50">
              <Plus size={12} aria-hidden="true" /> Save
            </button>
          </div>
        )}
      </section>

      <section className="rounded-2xl bg-[var(--av-surface)] p-[var(--av-support-row-pad)] shadow-[var(--av-shadow-sm)]">
        <h3 className="text-sm font-semibold text-[var(--av-text)]">Priorities</h3>
        <div className="mt-3 grid gap-2 sm:grid-cols-2 lg:grid-cols-4">
          {config.priorities.map((priority) => (
            <div key={priority.id} className="rounded-xl bg-[var(--av-surface-2)] p-3 text-xs">
              <p className="font-medium text-[var(--av-text)]">{priority.label}</p>
              <p className="text-[var(--av-text-muted)]">{priority.key} · weight {priority.weight}{priority.is_default ? ' · default' : ''}</p>
            </div>
          ))}
        </div>
        {canConfigure && (
          <div className="mt-4 grid gap-2 sm:grid-cols-5">
            <input value={priorityForm.key} onChange={(event) => setPriorityForm({ ...priorityForm, key: event.target.value })} placeholder="key" className="rounded-lg border border-[var(--av-border)] px-2 py-1.5 text-xs" />
            <input value={priorityForm.label} onChange={(event) => setPriorityForm({ ...priorityForm, label: event.target.value })} placeholder="Label" className="rounded-lg border border-[var(--av-border)] px-2 py-1.5 text-xs" />
            <input type="number" value={priorityForm.weight} onChange={(event) => setPriorityForm({ ...priorityForm, weight: Number(event.target.value) })} className="rounded-lg border border-[var(--av-border)] px-2 py-1.5 text-xs" aria-label="Weight" />
            <label className="inline-flex items-center gap-1 text-xs"><input type="checkbox" checked={priorityForm.isDefault} onChange={(event) => setPriorityForm({ ...priorityForm, isDefault: event.target.checked })} /> Default</label>
            <button type="button" onClick={() => void savePriority()} disabled={busy} className="inline-flex items-center justify-center gap-1 rounded-lg bg-[var(--av-primary)] px-3 py-1.5 text-xs font-medium text-white disabled:opacity-50">
              <Save size={12} aria-hidden="true" /> Save
            </button>
          </div>
        )}
      </section>

      <section className="rounded-2xl bg-[var(--av-surface)] p-[var(--av-support-row-pad)] shadow-[var(--av-shadow-sm)]">
        <h3 className="text-sm font-semibold text-[var(--av-text)]">SLA policies</h3>
        <p className="text-xs text-[var(--av-text-muted)]">A policy with a priority applies to that priority; a policy without one is the fallback.</p>
        <div className="mt-3 overflow-x-auto">
          <table className="w-full text-left text-xs">
            <thead className="text-[var(--av-text-muted)]">
              <tr>
                <th className="pb-2 font-medium">Name</th>
                <th className="pb-2 font-medium">Priority</th>
                <th className="pb-2 font-medium">First response</th>
                <th className="pb-2 font-medium">Resolution</th>
                <th className="pb-2 font-medium">Default</th>
              </tr>
            </thead>
            <tbody>
              {config.sla_policies.map((policy) => (
                <tr key={policy.id} className="border-t border-[var(--av-border)]">
                  <td className="py-2 text-[var(--av-text)]">{policy.name}</td>
                  <td className="py-2">{policy.priority_key ?? 'Any'}</td>
                  <td className="py-2">{policy.first_response_minutes} min</td>
                  <td className="py-2">{policy.resolution_minutes} min</td>
                  <td className="py-2">{policy.is_default ? 'Yes' : '—'}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
        {canConfigure && (
          <div className="mt-4 grid gap-2 sm:grid-cols-3 lg:grid-cols-6">
            <input value={slaForm.name} onChange={(event) => setSlaForm({ ...slaForm, name: event.target.value })} placeholder="Policy name" className="rounded-lg border border-[var(--av-border)] px-2 py-1.5 text-xs" />
            <select value={slaForm.priority} onChange={(event) => setSlaForm({ ...slaForm, priority: event.target.value })} className="rounded-lg border border-[var(--av-border)] px-2 py-1.5 text-xs">
              <option value="">Any priority</option>
              {config.priorities.map((priority) => <option key={priority.key} value={priority.key}>{priority.label}</option>)}
            </select>
            <input type="number" value={slaForm.firstResponse} onChange={(event) => setSlaForm({ ...slaForm, firstResponse: Number(event.target.value) })} className="rounded-lg border border-[var(--av-border)] px-2 py-1.5 text-xs" aria-label="First response minutes" />
            <input type="number" value={slaForm.resolution} onChange={(event) => setSlaForm({ ...slaForm, resolution: Number(event.target.value) })} className="rounded-lg border border-[var(--av-border)] px-2 py-1.5 text-xs" aria-label="Resolution minutes" />
            <label className="inline-flex items-center gap-1 text-xs"><input type="checkbox" checked={slaForm.isDefault} onChange={(event) => setSlaForm({ ...slaForm, isDefault: event.target.checked })} /> Default</label>
            <button type="button" onClick={() => void saveSla()} disabled={busy} className="inline-flex items-center justify-center gap-1 rounded-lg bg-[var(--av-primary)] px-3 py-1.5 text-xs font-medium text-white disabled:opacity-50">
              <Plus size={12} aria-hidden="true" /> Save
            </button>
          </div>
        )}
      </section>
    </div>
  )
}
