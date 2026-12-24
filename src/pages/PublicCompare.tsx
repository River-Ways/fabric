import { ArrowRight, CheckCircle2, Scale } from 'lucide-react'
import MarketingFooter from '../components/MarketingFooter'
import { AvenizeMark } from '../components/AvenizeMark'
import { Link, useParams } from 'react-router-dom'
import { useEffect } from 'react'
import { captureAttribution } from '../lib/attribution'

type Comparison = { name: string; rows: Array<[string, string, string]> }

const COMPARISONS: Record<string, Comparison> = {
  zoho: { name: 'Zoho', rows: [
    ['Primary scope', 'Business operating system connecting multiple domains', 'Broad business software suite with CRM and many applications'],
    ['Customer relationship management', 'Included as part of the connected operating model', 'Core CRM product family'],
    ['Finance / operations / people', 'Connected inside the Avenize operating model', 'Available across Zoho applications and editions'],
    ['Approach to comparison', 'Evaluate based on the workflows and data relationships your business needs', 'Evaluate the specific Zoho applications and editions required'],
  ]},
  hubspot: { name: 'HubSpot', rows: [
    ['Primary scope', 'Business operating system connecting commercial and operational domains', 'Customer platform centered on marketing, sales, service and CRM'],
    ['CRM', 'Connected to wider business workflows', 'Central product foundation'],
    ['Finance / operations / people', 'Part of the broader Avenize operating model', 'Often handled through integrations or other systems'],
    ['Best comparison question', 'Do you need the wider operating context connected?', 'Do you primarily need a customer platform around go-to-market workflows?'],
  ]},
  odoo: { name: 'Odoo', rows: [
    ['Primary scope', 'Connected business operating system', 'Integrated suite of business applications'],
    ['Modular applications', 'Connected around a shared business model', 'Large modular application ecosystem'],
    ['Implementation model', 'Designed for an Avenize-managed operating experience', 'Often configured around selected Odoo applications'],
    ['Best comparison question', 'Which workflows should be connected and visible together?', 'Which Odoo applications and configuration fit the operating requirements?'],
  ]},
  monday: { name: 'monday.com', rows: [
    ['Primary scope', 'Business operating system spanning customers, money, people and work', 'Work management platform with CRM and related products'],
    ['Work management', 'Part of a wider operating model', 'Core strength of the platform'],
    ['Finance / people / CRM', 'Connected within the broader business model', 'Available through products, integrations or configuration depending on need'],
    ['Best comparison question', 'Do you need business records and work connected beyond project tracking?', 'Do you mainly need flexible work management and related workflows?'],
  ]},
  clickup: { name: 'ClickUp', rows: [
    ['Primary scope', 'Connected business operating system', 'Productivity and work management platform'],
    ['Tasks / projects', 'Connected to customers, finance, people and operations', 'Core platform capability'],
    ['Business records', 'Designed as part of the operating model', 'Often centered around workspaces, tasks and connected features'],
    ['Best comparison question', 'Is the main problem disconnected business context?', 'Is the main problem organizing work and productivity?'],
  ]},
  asana: { name: 'Asana', rows: [
    ['Primary scope', 'Business operating system connecting work with commercial and operational context', 'Work management platform'],
    ['Project management', 'One part of the connected operating model', 'Core product area'],
    ['CRM / finance / people', 'Connected to the wider business record', 'Typically requires other systems or integrations for broader domains'],
    ['Best comparison question', 'Do teams need work connected to the state of the business?', 'Do teams primarily need structured project and task management?'],
  ]},
  salesforce: { name: 'Salesforce', rows: [
    ['Primary scope', 'Business operating system across commercial and operational domains', 'Customer relationship and CRM platform with a broad ecosystem'],
    ['CRM', 'One connected business domain', 'Core platform capability'],
    ['Finance / people / operations', 'Connected in the Avenize operating model', 'Usually assembled through products, integrations and ecosystem solutions'],
    ['Best comparison question', 'Do you want the wider business context in the same operating model?', 'Do you need an extensible CRM platform and ecosystem?'],
  ]},
}

export default function PublicCompare() {
  const { slug } = useParams()
  useEffect(() => {
    captureAttribution()
    const title = itemForSlug(slug)?.name ? `Avenize vs ${itemForSlug(slug)!.name}` : 'Avenize Comparisons — Business Software'
    document.title = title + ' | Avenize'
    setMeta('description', itemForSlug(slug) ? `Factual comparison of Avenize and ${itemForSlug(slug)!.name} across business scope, workflows and operating needs.` : 'Factual comparisons of Avenize with common business software, organized around scope, workflows and operating needs.')
    setCanonical(window.location.origin + window.location.pathname)
  }, [slug])
  const item = slug ? COMPARISONS[slug] : null
  if (!item) return <div><main className="min-h-screen bg-[var(--av-home-bg)] text-[var(--av-text)]"><Header /><section className="max-w-6xl mx-auto px-4 sm:px-6 py-20"><p className="text-sm font-semibold uppercase tracking-[.14em] text-[var(--av-primary)]">Compare</p><h1 className="mt-3 text-4xl sm:text-5xl font-semibold">Compare business software by operating need.</h1><p className="mt-5 max-w-3xl text-lg leading-8 text-[var(--av-text-secondary)]">Avenize comparisons are factual: compare scope, workflows, integrations and implementation requirements against your own needs.</p><div className="grid sm:grid-cols-2 lg:grid-cols-3 gap-4 mt-10">{Object.entries(COMPARISONS).map(([key,c])=><Link key={key} to={'/compare/avenize-vs-'+key} className="av-card p-5 hover:-translate-y-1 transition"><Scale size={18} className="text-[var(--av-primary)]"/><h2 className="mt-4 font-semibold">Avenize vs {c.name}</h2><span className="mt-3 inline-flex items-center gap-2 text-sm font-semibold text-[var(--av-primary)]">View comparison <ArrowRight size={14}/></span></Link>)}</div></section></main><MarketingFooter /></div>
  return <div><main className="min-h-screen bg-[var(--av-home-bg)] text-[var(--av-text)]"><Header /><article className="max-w-5xl mx-auto px-4 sm:px-6 py-16 sm:py-24"><div className="text-sm font-semibold uppercase tracking-[.14em] text-[var(--av-primary)]">Factual comparison</div><h1 className="mt-3 text-4xl sm:text-6xl font-semibold tracking-tight">Avenize vs {item.name}</h1><p className="mt-5 max-w-3xl text-lg leading-8 text-[var(--av-text-secondary)]">The useful comparison depends on the workflows, data relationships, integrations and operating model your business requires.</p><div className="mt-10 overflow-x-auto av-card"><table className="w-full min-w-[720px] text-sm"><thead><tr className="border-b border-[var(--av-border)] text-left"><th className="p-4 font-semibold">Area</th><th className="p-4 font-semibold">Avenize</th><th className="p-4 font-semibold">{item.name}</th></tr></thead><tbody>{item.rows.map(([area,a,b])=><tr key={area} className="border-b border-[var(--av-border)] last:border-0 align-top"><td className="p-4 font-medium">{area}</td><td className="p-4 leading-6 text-[var(--av-text-secondary)]">{a}</td><td className="p-4 leading-6 text-[var(--av-text-secondary)]">{b}</td></tr>)}</tbody></table></div><div className="mt-8 av-card p-6"><div className="flex gap-3"><CheckCircle2 size={18} className="text-[var(--av-success)] shrink-0 mt-0.5"/><p className="text-sm leading-6 text-[var(--av-text-secondary)]">Treat this page as a starting point. Product capabilities, editions and integrations change; verify the current vendor documentation and your required workflow before choosing software.</p></div></div><div className="mt-8 flex flex-wrap gap-3"><Link to="/growth" className="inline-flex items-center gap-2 rounded-xl px-4 min-h-11 bg-[var(--av-primary)] text-[var(--av-color-parchment)] text-sm font-semibold">Use free business tools <ArrowRight size={15}/></Link><Link to="/signup" className="inline-flex items-center gap-2 rounded-xl px-4 min-h-11 border border-[var(--av-border)] text-sm font-semibold">See Avenize <ArrowRight size={15}/></Link></div></article></main><MarketingFooter /></div>
}

function itemForSlug(slug?: string) { return slug ? COMPARISONS[slug] : undefined }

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

function Header(){return <header className="border-b border-[var(--av-border)] bg-[var(--av-color-parchment)]/85 backdrop-blur-xl"><div className="max-w-6xl mx-auto px-4 sm:px-6 py-5 flex items-center justify-between gap-4"><Link to="/" className="inline-flex items-center gap-2 font-semibold text-lg tracking-tight"><AvenizeMark size={28} aria-label="avenize" /><span>Avenize</span></Link><Link to="/resources" className="text-sm font-medium text-[var(--av-primary)]">Resources</Link></div></header>}
