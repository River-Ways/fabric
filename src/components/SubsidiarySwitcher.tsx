/**
 * SubsidiarySwitcher — group/subsidiary context switcher.
 * UI layering is provided by the canonical Avenize overlay primitives;
 * authorization remains server-side through RLS/RPCs.
 */
import { useState } from 'react'
import { ChevronDown, Building2, Plus, Check, Loader2, X } from 'lucide-react'
import { useBusiness } from '../lib/BusinessContext'
import { supabase } from '../lib/supabase'
import { useToast } from './Toast'
import { AvenizeOverlay } from './ui'

export function SubsidiarySwitcher() {
  const { activeBusinessId, accessibleBusinesses, canSwitch, setActiveBusiness, refresh } = useBusiness()
  const [open, setOpen] = useState(false)
  const [showCreate, setShowCreate] = useState(false)

  const canCreate = accessibleBusinesses.some(b => b.access_role === 'group_owner' || b.access_role === 'group_admin')
  if (!canSwitch && !canCreate) return null

  const active = accessibleBusinesses.find(b => b.business_id === activeBusinessId)
  const label = active?.name ?? 'Select business'

  return (
    <div className="relative">
      <button
        type="button"
        onClick={() => setOpen(o => !o)}
        className="inline-flex min-h-[40px] items-center gap-2 rounded-[var(--av-radius-sm)] border px-3 py-1.5 text-sm font-medium transition-colors hover:bg-[var(--av-primary-soft)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"
        style={{ background: 'var(--av-glass-bg-strong)', color: 'var(--av-text)', borderColor: 'var(--av-glass-border)' }}
        aria-label="Switch subsidiary"
        aria-expanded={open}
        aria-haspopup="menu"
      >
        <Building2 size={15} style={{ color: 'var(--av-primary)' }} />
        <span className="max-w-[140px] truncate">{label}</span>
        <ChevronDown size={14} style={{ color: 'var(--av-text-muted)' }} />
      </button>

      <AvenizeOverlay
        open={open}
        onOpenChange={setOpen}
        kind="menu"
        anchored
        ariaLabel="Your businesses"
        className="p-2"
      >
        <p className="px-3 py-2 text-[11px] font-medium uppercase tracking-wider" style={{ color: 'var(--av-text-muted)' }}>
          Your businesses
        </p>
        <div className="max-h-64 overflow-y-auto">
          {accessibleBusinesses.map(b => (
            <button
              key={b.business_id}
              type="button"
              onClick={() => { setActiveBusiness(b.business_id); setOpen(false) }}
              className="flex min-h-[44px] w-full items-center gap-2 rounded-[var(--av-radius-sm)] px-3 py-2 text-left transition-colors hover:bg-[var(--av-surface-2)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"
            >
              <Building2 size={15} style={{ color: b.business_id === activeBusinessId ? 'var(--av-primary)' : 'var(--av-text-muted)' }} />
              <span className="min-w-0 flex-1">
                <span className="block truncate text-sm font-medium" style={{ color: 'var(--av-text)' }}>{b.name ?? 'Untitled'}</span>
                <span className="block text-[11px] capitalize" style={{ color: 'var(--av-text-muted)' }}>
                  {b.entity_type ?? 'company'} · {b.access_role.replace('group_', '')}
                </span>
              </span>
              {b.business_id === activeBusinessId && <Check size={15} style={{ color: 'var(--av-primary)' }} />}
            </button>
          ))}
        </div>
        {canCreate && (
          <>
            <div className="my-1 border-t" style={{ borderColor: 'var(--av-glass-border)' }} />
            <button
              type="button"
              onClick={() => { setShowCreate(true); setOpen(false) }}
              className="flex min-h-[44px] w-full items-center gap-2 rounded-[var(--av-radius-sm)] px-3 py-2 text-sm font-medium transition-colors hover:bg-[var(--av-surface-2)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"
              style={{ color: 'var(--av-primary)' }}
            >
              <Plus size={15} /> New subsidiary
            </button>
          </>
        )}
      </AvenizeOverlay>

      {showCreate && (
        <CreateSubsidiaryModal
          onClose={() => setShowCreate(false)}
          onCreated={() => { refresh(); setShowCreate(false) }}
        />
      )}
    </div>
  )
}

function CreateSubsidiaryModal({ onClose, onCreated }: { onClose: () => void; onCreated: () => void }) {
  const { toast } = useToast()
  const [name, setName] = useState('')
  const [entityType, setEntityType] = useState<'subsidiary' | 'branch' | 'business_unit'>('subsidiary')
  const [industry, setIndustry] = useState('')
  const [saving, setSaving] = useState(false)

  const handleCreate = async () => {
    if (!name.trim()) { toast('error', 'Enter a subsidiary name'); return }
    setSaving(true)
    try {
      const { error } = await supabase.rpc('create_subsidiary', {
        p_name: name.trim(),
        p_entity_type: entityType,
        p_industry: industry.trim() || null,
      })
      if (error) throw error
      toast('success', `${entityType} created`)
      onCreated()
    } catch (e: any) {
      toast('error', e.message || 'Could not create subsidiary')
    } finally {
      setSaving(false)
    }
  }

  return (
    <AvenizeOverlay
      open
      onOpenChange={open => { if (!open) onClose() }}
      kind="modal"
      side="center"
      ariaLabel="New subsidiary"
    >
      <div className="w-full max-w-md overflow-hidden">
        <div className="flex items-center justify-between gap-4 border-b px-6 py-4" style={{ borderColor: 'var(--av-border)' }}>
          <h3 className="text-lg font-semibold" style={{ color: 'var(--av-text)' }}>New subsidiary</h3>
          <button type="button" onClick={onClose} className="inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-[var(--av-radius-sm)] hover:bg-[var(--av-primary-soft)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]" aria-label="Close new subsidiary dialog">
            <X size={18} style={{ color: 'var(--av-text-muted)' }} />
          </button>
        </div>
        <div className="p-6">
          <p className="mb-4 text-sm" style={{ color: 'var(--av-text-secondary)' }}>
            Add a subsidiary, branch, or business unit under your organization. You'll be able to switch into it immediately.
          </p>
          <div className="space-y-3">
            <div>
              <label className="mb-1 block text-xs font-medium" style={{ color: 'var(--av-text-secondary)' }}>Name</label>
              <input value={name} onChange={e => setName(e.target.value)} placeholder="e.g. Lagos Branch" className="w-full rounded-[var(--av-radius-sm)] px-3 py-2 text-sm focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]" style={{ background: 'var(--av-surface-2)', border: '1px solid var(--av-glass-border)', color: 'var(--av-text)' }} />
            </div>
            <div>
              <label className="mb-1 block text-xs font-medium" style={{ color: 'var(--av-text-secondary)' }}>Type</label>
              <div className="flex gap-2">
                {(['subsidiary', 'branch', 'business_unit'] as const).map(t => (
                  <button key={t} type="button" onClick={() => setEntityType(t)} className="min-h-[44px] flex-1 rounded-[var(--av-radius-sm)] px-3 py-2 text-sm capitalize transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]" style={entityType === t ? { background: 'var(--av-primary)', color: 'var(--av-surface)' } : { background: 'var(--av-surface-2)', color: 'var(--av-text-secondary)', border: '1px solid var(--av-glass-border)' }}>
                    {t.replace('_', ' ')}
                  </button>
                ))}
              </div>
            </div>
            <div>
              <label className="mb-1 block text-xs font-medium" style={{ color: 'var(--av-text-secondary)' }}>Industry (optional)</label>
              <input value={industry} onChange={e => setIndustry(e.target.value)} placeholder="e.g. retail" className="w-full rounded-[var(--av-radius-sm)] px-3 py-2 text-sm focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]" style={{ background: 'var(--av-surface-2)', border: '1px solid var(--av-glass-border)', color: 'var(--av-text)' }} />
            </div>
          </div>
          <div className="mt-6 flex gap-2">
            <button type="button" onClick={onClose} className="min-h-[44px] flex-1 rounded-[var(--av-radius-sm)] px-4 py-2.5 text-sm font-medium" style={{ background: 'var(--av-surface-2)', color: 'var(--av-text-secondary)' }}>Cancel</button>
            <button type="button" onClick={handleCreate} disabled={saving} className="min-h-[44px] flex-1 rounded-[var(--av-radius-sm)] px-4 py-2.5 text-sm font-medium text-white disabled:opacity-50" style={{ background: 'var(--av-primary)' }}>
              {saving ? <Loader2 size={16} className="mx-auto animate-spin" /> : 'Create'}
            </button>
          </div>
        </div>
      </div>
    </AvenizeOverlay>
  )
}
