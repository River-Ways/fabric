import { formatDate } from '../lib/format'
import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { supabase } from '../lib/supabase'
import { BookOpen, CheckCircle2, Clock3, ArrowRight } from 'lucide-react'

type Decision = { id:string; title:string; hypothesis:string; review_date:string|null; status:string; actual_outcome:string|null; what_learned:string|null }

export function DecisionReviewCard({ businessId }:{businessId?:string|null}) {
  const [rows,setRows]=useState<Decision[]>([])
  useEffect(()=>{
    if(!businessId) return
    let active=true
    supabase.from('decisions').select('id,title,hypothesis,review_date,status,actual_outcome,what_learned')
      .eq('business_id',businessId).eq('status','made').not('review_date','is',null)
      .lte('review_date',new Date().toISOString().slice(0,10)).order('review_date',{ascending:true}).limit(3)
      .then(({data})=>{if(active)setRows((data||[]) as Decision[])})
    return ()=>{active=false}
  },[businessId])

  if(!rows.length) return null
  return <section className="av-card-base av-visual-card av-visual-card--action p-5" aria-labelledby="decision-review-title">
    <div className="flex items-start justify-between gap-4">
      <div><div className="flex items-center gap-2 text-xs font-medium uppercase tracking-wide text-[var(--av-text-muted)]"><BookOpen size={14}/> Learn from decisions</div>
        <h2 id="decision-review-title" className="mt-2 text-lg font-semibold text-[var(--av-text)]">A few decisions are ready to review.</h2>
        <p className="mt-1 text-sm text-[var(--av-text-secondary)]">Close the loop: compare what you expected with what happened, then keep the lesson for next time.</p>
      </div>
      <Clock3 size={18} className="text-[var(--av-text-muted)]"/>
    </div>
    <div className="mt-4 space-y-2">{rows.map(d=><div key={d.id} className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3">
      <div className="flex items-start justify-between gap-3"><div><p className="text-sm font-medium text-[var(--av-text)]">{d.title}</p><p className="mt-1 text-xs text-[var(--av-text-secondary)]">Review due {d.review_date ? formatDate(new Date(d.review_date)) : 'now'} · expected: {d.hypothesis}</p></div><span className="inline-flex items-center gap-1 text-xs text-[var(--av-warning)]"><Clock3 size={12}/> Review</span></div>
    </div>)}</div>
    <Link to="/app/memory" className="mt-4 inline-flex items-center gap-1 text-sm font-medium text-[var(--av-primary)] hover:underline">Review and record what you learned <ArrowRight size={14}/></Link>
  </section>
}
