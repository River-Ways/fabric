import { useState } from 'react'
import { ChevronDown, Building2, Plus, Check, Loader2 } from 'lucide-react'
import { useBusiness } from '../lib/BusinessContext'
import { supabase } from '../lib/supabase'
import { useToast } from './Toast'
import { Button } from '@/components/ui/button'
import { Input } from '@/components/ui/input'
import { Label } from '@/components/ui/label'
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog'
import { Card, CardContent } from '@/components/ui/card'
import { Popover, PopoverContent, PopoverTrigger } from '@/components/ui/popover'

export function SubsidiarySwitcher() {
  const { activeBusinessId, accessibleBusinesses, canSwitch, setActiveBusiness, refresh } = useBusiness()
  const [open, setOpen] = useState(false)
  const [showCreate, setShowCreate] = useState(false)
  const canCreate = accessibleBusinesses.some(b => b.access_role === 'group_owner' || b.access_role === 'group_admin')
  if (!canSwitch && !canCreate) return null
  const active = accessibleBusinesses.find(b => b.business_id === activeBusinessId)

  return (
    <Popover open={open} onOpenChange={setOpen}>
      <div className="relative">
        <PopoverTrigger asChild={false} className="inline-flex">
          <Button variant="outline" size="sm" aria-label="Switch subsidiary" className="max-w-[220px] gap-2 bg-[var(--av-glass-bg-strong)]">
            <Building2 className="h-4 w-4 text-[var(--av-primary)]" />
            <span className="truncate">{active?.name ?? 'Select business'}</span>
            <ChevronDown className="h-4 w-4 text-[var(--av-text-muted)]" />
          </Button>
        </PopoverTrigger>
        <PopoverContent align="end" className="w-72 p-2">
          <p className="px-3 py-2 text-[11px] font-medium uppercase tracking-wider text-[var(--av-text-muted)]">Your businesses</p>
          <div className="max-h-64 overflow-y-auto">
            {accessibleBusinesses.map(b => (
              <Button
                key={b.business_id}
                variant="ghost"
                className="h-auto w-full justify-start gap-2 px-3 py-2 text-left"
                onClick={() => { setActiveBusiness(b.business_id); setOpen(false) }}
              >
                <Building2 className={`h-4 w-4 ${b.business_id === activeBusinessId ? 'text-[var(--av-primary)]' : 'text-[var(--av-text-muted)]'}`} />
                <span className="min-w-0 flex-1">
                  <span className="block truncate text-sm font-medium">{b.name ?? 'Untitled'}</span>
                  <span className="block text-[11px] capitalize text-[var(--av-text-muted)]">{b.entity_type ?? 'company'} · {b.access_role.replace('group_', '')}</span>
                </span>
                {b.business_id === activeBusinessId && <Check className="h-4 w-4 text-[var(--av-primary)]" />}
              </Button>
            ))}
          </div>
          {canCreate && (
            <>
              <div className="my-1 border-t border-[var(--av-border)]" />
              <Button variant="ghost" className="w-full justify-start gap-2 text-[var(--av-primary)]" onClick={() => { setShowCreate(true); setOpen(false) }}>
                <Plus className="h-4 w-4" />New subsidiary
              </Button>
            </>
          )}
        </PopoverContent>
      </div>
      <CreateSubsidiaryDialog open={showCreate} onClose={() => setShowCreate(false)} onCreated={() => { refresh(); setShowCreate(false) }} />
    </Popover>
  )
}

function CreateSubsidiaryDialog({ open, onClose, onCreated }: { open: boolean; onClose: () => void; onCreated: () => void }) {
  const { toast } = useToast()
  const [name, setName] = useState('')
  const [entityType, setEntityType] = useState<'subsidiary' | 'branch' | 'business_unit'>('subsidiary')
  const [industry, setIndustry] = useState('')
  const [saving, setSaving] = useState(false)

  const handleCreate = async () => {
    if (!name.trim()) { toast('error', 'Enter a subsidiary name'); return }
    setSaving(true)
    try {
      const { error } = await supabase.rpc('create_subsidiary', { p_name: name.trim(), p_entity_type: entityType, p_industry: industry.trim() || null })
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
    <Dialog open={open} onOpenChange={(value) => !value && onClose()}>
      <DialogContent className="max-w-md">
        <DialogHeader>
          <DialogTitle>New subsidiary</DialogTitle>
          <DialogDescription>Add a subsidiary, branch, or business unit under your organization.</DialogDescription>
        </DialogHeader>
        <Card className="border-0 shadow-none">
          <CardContent className="space-y-4 p-0">
            <div>
              <Label htmlFor="subsidiary-name">Name</Label>
              <Input id="subsidiary-name" value={name} onChange={(e) => setName(e.target.value)} placeholder="e.g. Lagos Branch" className="mt-1.5" />
            </div>
            <div>
              <Label>Type</Label>
              <div className="mt-1.5 grid grid-cols-3 gap-2">
                {(['subsidiary', 'branch', 'business_unit'] as const).map(t => (
                  <Button key={t} type="button" size="sm" variant={entityType === t ? 'default' : 'outline'} onClick={() => setEntityType(t)} className="capitalize">
                    {t.replace('_', ' ')}
                  </Button>
                ))}
              </div>
            </div>
            <div>
              <Label htmlFor="subsidiary-industry">Industry <span className="font-normal text-[var(--av-text-muted)]">(optional)</span></Label>
              <Input id="subsidiary-industry" value={industry} onChange={(e) => setIndustry(e.target.value)} placeholder="e.g. retail" className="mt-1.5" />
            </div>
          </CardContent>
        </Card>
        <DialogFooter>
          <Button variant="outline" onClick={onClose}>Cancel</Button>
          <Button onClick={handleCreate} disabled={saving}>{saving ? <Loader2 className="h-4 w-4 animate-spin" /> : 'Create'}</Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  )
}
