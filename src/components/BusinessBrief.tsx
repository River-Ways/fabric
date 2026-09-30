import { ArrowRight, CircleAlert, Lightbulb, Target, TrendingUp } from 'lucide-react'
import { Link } from 'react-router-dom'
import { formatNumber } from '../lib/format'

type BriefStats = { revenue:number; revenueChange:number; pipeline:number; dealCount:number; people:number; overdue:number; pendingTasks:number; lowStock:number; activeProjects:number; overdueInvoices:number; staleDeals:number }

export function BusinessBrief({ firstName, stats, hasFinance, hasCRM, hasInventory, hasProjects, attentionCount }:{ firstName:string; stats:BriefStats; hasFinance:boolean; hasCRM:boolean; hasInventory:boolean; hasProjects:boolean; attentionCount:number }) {
  const signals:string[]=[]
  if (hasFinance && stats.revenue>0) signals.push('Revenue is '+(stats.revenueChange>=0?'up ':'down ')+Math.abs(stats.revenueChange)+'% versus last month.')
  if (hasCRM && stats.pipeline>0) signals.push(stats.dealCount+' open opportunities represent '+formatNumber(stats.pipeline)+' in pipeline.')
  if (hasProjects && stats.activeProjects>0) signals.push(stats.activeProjects+' active project'+(stats.activeProjects===1?' is':'s are')+' currently in progress.')
  if (hasInventory && stats.lowStock>0) signals.push(stats.lowStock+' product'+(stats.lowStock===1?' is':'s are')+' at or below the low-stock threshold.')
  if (!signals.length) signals.push('Avenize is still learning your operating rhythm. Start with one customer, task, project or financial record.')
  const actions:{label:string;to:string}[]=[]
  if (stats.overdue>0) actions.push({label:'Clear '+stats.overdue+' overdue task'+(stats.overdue===1?'':'s'),to:'/app/tasks'})
  if (hasFinance && stats.overdueInvoices>0) actions.push({label:'Review '+stats.overdueInvoices+' overdue invoice'+(stats.overdueInvoices===1?'':'s'),to:'/app/payments'})
  if (hasCRM && stats.staleDeals>0) actions.push({label:'Follow up '+stats.staleDeals+' stale deal'+(stats.staleDeals===1?'':'s'),to:'/app/crm'})
  if (hasInventory && stats.lowStock>0) actions.push({label:'Review low stock',to:'/app/inventory'})
  if (!actions.length && stats.pendingTasks>0) actions.push({label:'Work your '+stats.pendingTasks+' pending task'+(stats.pendingTasks===1?'':'s'),to:'/app/tasks'})
  if (!actions.length) actions.push({label:'Capture what matters next',to:'/app/capture'})
  return <section className='av-card-base av-visual-card av-visual-card--story overflow-hidden p-5 md:p-6' aria-labelledby='business-brief-title'>
    <div className='flex flex-col gap-5 lg:flex-row lg:items-start lg:justify-between'>
      <div className='max-w-2xl'><div className='flex items-center gap-2 text-xs font-medium uppercase tracking-wide text-[var(--av-text-muted)]'><Lightbulb size={14}/> Business brief</div><h2 id='business-brief-title' className='mt-2 text-xl font-semibold text-[var(--av-text)]'>Here is what matters, {firstName}.</h2><p className='mt-1 text-sm text-[var(--av-text-secondary)]'>See what changed, understand why it matters, then act.</p></div>
      <div className='shrink-0 rounded-xl bg-[var(--av-surface-2)] px-3 py-2 text-sm text-[var(--av-text-secondary)]'><span className='font-semibold text-[var(--av-text)]'>{attentionCount}</span> {attentionCount===1?'thing':'things'} need attention</div>
    </div>
    <div className='mt-5 grid gap-3 md:grid-cols-3'>
      <div data-avenize-object='card' data-avenize-state='populated' className='rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4'><div data-avenize-object='identity' className='flex items-center gap-2 text-sm font-medium'><TrendingUp size={15}/> What is happening?</div><p data-avenize-object='context' className='mt-2 text-sm leading-6 text-[var(--av-text-secondary)]'>{signals[0]}</p></div>
      <div data-avenize-object='card' data-avenize-state={attentionCount > 0 ? 'populated' : 'empty'} className='rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4'><div data-avenize-object='identity' className='flex items-center gap-2 text-sm font-medium'><CircleAlert size={15}/> What matters?</div><p data-avenize-object='context' className='mt-2 text-sm leading-6 text-[var(--av-text-secondary)]'>{attentionCount>0?'Resolve the highest-impact attention item before adding more work.':'No urgent attention signal is currently surfaced from your active tools.'}</p></div>
      <div data-avenize-object='card' data-avenize-state={actions.length ? 'populated' : 'empty'} className='rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4'><div data-avenize-object='identity' className='flex items-center gap-2 text-sm font-medium'><Target size={15}/> What next?</div><div data-avenize-object='action' className='mt-2 space-y-2'>{actions.slice(0,2).map(a=><Link key={a.to+a.label} to={a.to} data-avenize-action='primary' className='flex items-center justify-between gap-2 text-sm font-medium hover:underline'><span>{a.label}</span><ArrowRight size={14}/></Link>)}</div></div>
    </div>
  </section>
}