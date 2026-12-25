import { formatDate } from '../lib/format'
import { useCallback, useEffect, useState } from 'react'
import { supabase } from '../lib/supabase'
import { BookOpen, CheckCircle2, Clock3, ArrowRight, X } from 'lucide-react'

type Decision = { id:string; title:string; hypothesis:string; review_date:string|null; status:string }

export function DecisionReviewCard({ businessId }:{businessId?:string|null}) {
  const [rows,setRows]=useState<Decision[]>([])
  const [selected,setSelected]=useState<Decision|null>(null)
  const [outcome,setOutcome]=useState('')
  const [worked,setWorked]=useState('')
  const [learned,setLearned]=useState('')
  const [saving,setSaving]=useState(false)
  const [error,setError]=useState('')

  const load = useCallback(async () => {
    if (!businessId) {
      setRows([])
      return
    }
    const { data } = await supabase.from('decisions').select('id,title,hypothesis,review_date,status')
      .eq('business_id', businessId).eq('status', 'made').not('review_date', 'is', null)
      .lte('review_date', new Date().toISOString().slice(0, 10)).order('review_date', { ascending: true }).limit(3)
    setRows((data || []) as Decision[])
  }, [businessId])
  useEffect(() => { void load() }, [load])

  async function save(){
    if(!selected||!outcome.trim()||!learned.trim())return
    setSaving(true);setError('')
    const {error:e}=await supabase.rpc('record_decision_learning',{
      p_decision_id:selected.id,p_actual_outcome:outcome.trim(),p_what_worked:worked.trim()||null,
      p_what_learned:learned.trim(),p_tags:[],
    })
    if(e){setError(e.message);setSaving(false);return}
    setSaving(false);setSelected(null);setOutcome('');setWorked('');setLearned('');await load()
  }

  if(!rows.length)return null
  return <>
    <section className='av-card-base av-visual-card av-visual-card--action p-5' aria-labelledby='decision-review-title'>
      <div className='flex items-start justify-between gap-4'>
        <div>
          <div className='flex items-center gap-2 text-xs font-medium uppercase tracking-wide text-[var(--av-text-muted)]'><BookOpen size={14}/> Learn from decisions</div>
          <h2 id='decision-review-title' className='mt-2 text-lg font-semibold text-[var(--av-text)]'>A few decisions are ready to review.</h2>
          <p className='mt-1 text-sm leading-6 text-[var(--av-text-secondary)]'>Compare what you expected with what happened. Keep the lesson so the business can use it again.</p>
        </div>
        <Clock3 size={18} className='text-[var(--av-text-muted)]'/>
      </div>
      <div className='mt-4 grid gap-2'>
        {rows.map(d=><button key={d.id} onClick={()=>setSelected(d)}
          className='w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3 text-left transition hover:border-[var(--av-primary)] hover:bg-[var(--av-surface-2)]'>
          <div className='flex items-start justify-between gap-3'><div><p className='text-sm font-medium text-[var(--av-text)]'>{d.title}</p><p className='mt-1 text-xs leading-5 text-[var(--av-text-secondary)]'>Review due {d.review_date ? formatDate(new Date(d.review_date)) : 'now'} · expected: {d.hypothesis}</p></div><span className='inline-flex shrink-0 items-center gap-1 text-xs text-[var(--av-warning)]'><Clock3 size={12}/> Review</span></div>
        </button>)}
      </div>
      <div className='mt-4 flex items-center justify-between gap-3'>
        <p className='text-xs text-[var(--av-text-muted)]'>Recognize → Understand → Decide → Act → Learn → Implement → Improve</p>
        <a href='/app/memory' className='inline-flex shrink-0 items-center gap-1 text-sm font-medium text-[var(--av-primary)] hover:underline'>Open memory <ArrowRight size={14}/></a>
      </div>
    </section>
    {selected&&<div className='fixed inset-0 z-50 flex items-end justify-center bg-black/30 p-4 md:items-center' role='dialog' aria-modal='true' aria-labelledby='decision-review-dialog'>
      <div className='max-h-[85vh] w-full max-w-lg overflow-y-auto rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-5 shadow-[var(--av-design-shadow-hover)]'>
        <div className='flex items-start justify-between gap-4'><div><h3 id='decision-review-dialog' className='text-lg font-semibold text-[var(--av-text)]'>What actually happened?</h3><p className='mt-1 text-sm text-[var(--av-text-secondary)]'>{selected.title}</p></div><button aria-label='Close' onClick={()=>setSelected(null)}><X size={18}/></button></div>
        <div className='mt-4 space-y-3'>
          <label className='block'><span className='mb-1 block text-xs font-medium text-[var(--av-text-secondary)]'>Actual outcome</span><textarea value={outcome} onChange={e=>setOutcome(e.target.value)} rows={3} className='w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3 text-sm' placeholder='What happened?' /></label>
          <label className='block'><span className='mb-1 block text-xs font-medium text-[var(--av-text-secondary)]'>What worked? <span className='font-normal'>(optional)</span></span><textarea value={worked} onChange={e=>setWorked(e.target.value)} rows={2} className='w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3 text-sm' placeholder='What should we repeat?' /></label>
          <label className='block'><span className='mb-1 block text-xs font-medium text-[var(--av-text-secondary)]'>What did we learn?</span><textarea value={learned} onChange={e=>setLearned(e.target.value)} rows={3} className='w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3 text-sm' placeholder='What should change next time?' /></label>
          {error&&<p className='text-sm text-[var(--av-danger)]'>{error}</p>}
        </div>
        <div className='mt-5 flex justify-end gap-2'><button onClick={()=>setSelected(null)} className='rounded-xl px-3 py-2 text-sm text-[var(--av-text-secondary)]'>Cancel</button><button onClick={save} disabled={saving||!outcome.trim()||!learned.trim()} className='inline-flex items-center gap-2 rounded-xl bg-[var(--av-primary)] px-4 py-2 text-sm font-medium text-white disabled:opacity-50'><CheckCircle2 size={15}/>{saving?'Saving…':'Record learning'}</button></div>
      </div>
    </div>}
  </>
}
