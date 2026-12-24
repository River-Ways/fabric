import { ArrowRight, CheckCircle2 } from 'lucide-react'
import MarketingFooter from '../components/MarketingFooter'
import { AvenizeMark } from '../components/AvenizeMark'
import { Link, useParams } from 'react-router-dom'
import { useEffect } from 'react'
import { captureAttribution } from '../lib/attribution'

const INDUSTRIES: Record<string,{name:string; problems:string[]; outcomes:string[]}> = {
  'professional-services': { name:'Professional Services', problems:['Scattered client work and follow-ups','Limited visibility across projects, people and cash','Too much operational knowledge held in individuals'], outcomes:['Connect clients, projects, tasks and commercial activity','See ownership and blocked work clearly','Give leadership one current operating picture'] },
  'construction': { name:'Construction & Contracting', problems:['Projects, procurement and cash moving on different timelines','Approval and responsibility gaps','Difficulty seeing delivery risk early'], outcomes:['Connect projects, procurement, people and finance','Make approvals and ownership visible','Surface operational signals before they become surprises'] },
  'retail': { name:'Retail & Distribution', problems:['Customer demand and stock decisions disconnected','Sales activity difficult to reconcile with money','Multiple teams working from different views'], outcomes:['Connect customers, sales, inventory and finance','Track work and accountability across teams','Use business data as one connected operating picture'] },
  'education': { name:'Education & Training', problems:['Learners, programmes and operations spread across systems','Follow-up and enrolment visibility gaps','Administrative work competing with delivery'], outcomes:['Connect people, programmes, tasks and customer records','Keep ownership and follow-up visible','Give leadership a current view of operations'] },
}
export default function IndustryPage(){
  useEffect(() => { captureAttribution() }, [])
  const {slug=''}=useParams()
  const d=INDUSTRIES[slug]||INDUSTRIES['professional-services']
  useEffect(() => {
    document.title = `Avenize for ${d.name} | Business Operating System`
    setMeta('description', `See how Avenize can connect customers, people, work and money for ${d.name.toLowerCase()} businesses.`)
    setCanonical(window.location.origin + window.location.pathname)
  }, [d.name])

  return <div><main className="min-h-screen bg-[var(--av-color-parchment)] text-[var(--av-text)]"><header className="border-b border-[var(--av-border)]"><div className="max-w-6xl mx-auto px-4 sm:px-6 py-5 flex justify-between"><Link to="/" className="inline-flex items-center gap-2 font-semibold text-lg tracking-tight"><AvenizeMark size={28} aria-label="avenize" /><span>Avenize</span></Link><Link to="/signup" className="font-semibold text-sm text-[var(--av-primary)]">Get started</Link></div></header><section className="max-w-5xl mx-auto px-4 sm:px-6 py-20"><p className="text-sm font-semibold uppercase tracking-[.14em] text-[var(--av-primary)]">Avenize for {d.name}</p><h1 className="mt-3 text-4xl sm:text-6xl font-semibold tracking-tight">Run the business without losing the connections between the work.</h1><p className="mt-6 text-lg leading-8 text-[var(--av-text-secondary)] max-w-3xl">Avenize brings the relationships between customers, people, work and money into one operating view. The exact setup depends on how your business works.</p><div className="grid md:grid-cols-2 gap-6 mt-12"><div className="av-card p-7"><h2 className="text-xl font-semibold">Common operating challenges</h2><ul className="mt-5 space-y-3">{d.problems.map(x=><li key={x} className="flex gap-3 text-sm leading-6"><span className="mt-1 w-2 h-2 rounded-full bg-[var(--av-primary)] shrink-0"/>{x}</li>)}</ul></div><div className="av-card p-7"><h2 className="text-xl font-semibold">What a connected view can help with</h2><ul className="mt-5 space-y-3">{d.outcomes.map(x=><li key={x} className="flex gap-3 text-sm leading-6"><CheckCircle2 size={17} className="mt-0.5 text-[var(--av-success)] shrink-0"/>{x}</li>)}</ul></div></div><div className="mt-10"><Link to="/signup" className="inline-flex items-center gap-2 rounded-xl px-6 py-4 bg-[var(--av-primary)] text-[var(--av-color-parchment)] font-semibold">See your business in Avenize <ArrowRight size={17}/></Link></div></section></main><MarketingFooter /></div>}

function setMeta(name: string, content: string) {
  let el = document.querySelector(`meta[name="${name}"]`) as HTMLMetaElement | null
  if (!el) { el = document.createElement('meta'); el.name = name; document.head.appendChild(el) }
  el.content = content
}

function setCanonical(href: string) {
  let el = document.querySelector('link[rel="canonical"]') as HTMLLinkElement | null
  if (!el) { el = document.createElement('link'); el.rel = 'canonical'; document.head.appendChild(el) }
  el.href = href
}
