import { useCallback, useEffect, useState } from 'react'
import { Coffee, Pause, Play, RefreshCw, Square } from 'lucide-react'
import { supabase } from '../lib/supabase'
import { MotionButton } from './OrganismMotion'

export default function ActivityLifecycleControl({
  businessId,
  staffId,
  lifecycleType,
  compact = false,
  allowClose = true,
}: {
  businessId: string
  staffId: string
  lifecycleType: string
  compact?: boolean
  allowClose?: boolean
}) {
  const [lifecycleId, setLifecycleId] = useState<string | null>(null)
  const [state, setState] = useState<'active' | 'paused' | 'closed' | null>(null)
  const [busy, setBusy] = useState(false)

  const load = useCallback(async () => {
    const { data, error } = await supabase
      .from('business_activity_lifecycles')
      .select('id,state')
      .eq('business_id', businessId)
      .eq('actor_staff_id', staffId)
      .eq('lifecycle_type', lifecycleType)
      .in('state', ['open', 'active', 'paused'])
      .order('started_at', { ascending: false })
      .limit(1)
      .maybeSingle()
    if (!error) {
      setLifecycleId(data?.id ?? null)
      setState(data?.state === 'paused' ? 'paused' : data ? 'active' : null)
    }
  }, [businessId, lifecycleType, staffId])

  useEffect(() => { void load() }, [load])

  const run = async (action: 'pause' | 'resume' | 'close') => {
    if (!lifecycleId) return
    setBusy(true)
    try {
      const rpc = action === 'pause' ? 'pause_business_activity' : action === 'resume' ? 'resume_business_activity' : 'close_business_activity'
      const args = action === 'pause'
        ? { p_lifecycle_id: lifecycleId, p_reason: 'User initiated break' }
        : action === 'resume'
          ? { p_lifecycle_id: lifecycleId }
          : { p_lifecycle_id: lifecycleId, p_metadata: { source: 'lifecycle_control' } }
      const { error } = await supabase.rpc(rpc, args)
      if (error) throw error
      await load()
    } finally {
      setBusy(false)
    }
  }

  if (!lifecycleId) return null

  const canClose = allowClose && lifecycleType !== 'attendance'
  return <div className={`flex ${compact ? 'items-center gap-2' : 'flex-col sm:flex-row sm:items-center gap-3'} rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3`}>
    <div className="flex items-center gap-2 text-xs text-[var(--av-text)]/60 mr-auto">
      {state === 'paused' ? <Coffee size={14} /> : <Play size={14} />}
      <span>{state === 'paused' ? 'On break' : 'Active session'}</span>
    </div>
    <div className="flex items-center gap-2">
      {state === 'active' ? <MotionButton onClick={() => void run('pause')} disabled={busy} className="px-3 py-2 rounded-lg border border-[var(--av-border)] text-xs font-medium"><Pause size={13} className="inline mr-1"/>Break</MotionButton> : <MotionButton onClick={() => void run('resume')} disabled={busy} className="px-3 py-2 rounded-lg bg-[var(--av-primary)] text-white text-xs font-medium"><Play size={13} className="inline mr-1"/>Resume</MotionButton>}
      {canClose && <MotionButton onClick={() => void run('close')} disabled={busy} className="px-3 py-2 rounded-lg bg-black text-white text-xs font-medium"><Square size={12} className="inline mr-1"/>Close</MotionButton>}
      {busy && <RefreshCw size={14} className="animate-spin text-[var(--av-text)]/50" />}
    </div>
  </div>
}
