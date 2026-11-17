import { ArrowRight, BookOpen, Calculator, CheckCircle2, FileText, Lightbulb, Map, Search, Target, TrendingUp, Users, Wallet } from 'lucide-react'
import MarketingFooter from '../components/MarketingFooter'
import { AvenizeMark } from '../components/AvenizeMark'
import { Link } from 'react-router-dom'
import { useEffect, useMemo, useState } from 'react'
import { captureAttribution } from '../lib/attribution'

type Resource = {
  title: string
  body: string
  category: string
  href: string
  action: string
  icon: typeof CheckCircle2
}

const resources: Resource[] = [
  { title: 'Business Health Check', body: 'A five-question visibility check across cash, sales, customers, people and execution.', category: 'Diagnose', href: '/growth', action: 'Run the check', icon: CheckCircle2 },
  { title: 'Business Metrics Toolkit', body: 'Calculate margin, break-even, ROI, runway, conversion and customer value using the numbers you already know.', category: 'Measure', href: '/growth', action: 'Open toolkit', icon: Calculator },
  { title: 'Business Operating System Guide', body: 'A plain-language guide to connecting customers, work, people and money in one operating view.', category: 'Learn', href: '/answers/business-operating-system', action: 'Read the guide', icon: BookOpen },
  { title: 'Decision Clarity Checklist', body: 'Before a major decision, check the evidence, owner, dependencies, timing and expected business effect.', category: 'Decide', href: '/signup', action: 'Use in Avenize', icon: Target },
  { title: 'Growth Planning Worksheet', body: 'Turn a growth idea into a measurable plan with audience, problem, channel, action and outcome.', category: 'Plan', href: '/growth', action: 'Start planning', icon: FileText },
  { title: 'Market Questions Library', body: 'Questions for understanding customers, competitors, demand and changing market conditions without pretending assumptions are facts.', category: 'Discover', href: '/app/discovery', action: 'Open Discovery', icon: Lightbulb },
  { title: 'Market Pulse', body: 'Bring recorded customer demand and source-backed market observations into one owner-facing view.', category: 'Discover', href: '/market', action: 'Open Market Pulse', icon: TrendingUp },
  { title: 'Growth Command Center', body: 'Connect acquisition, activation, attributed revenue, CAC and customer value into one measurable growth picture.', category: 'Measure', href: '/app/growth-center', action: 'Open Growth Center', icon: TrendingUp },
  { title: 'Organic Growth Engine', body: 'A practical listen → build → measure loop for turning validated demand into useful content and measurable outcomes.', category: 'Acquire', href: '/app/growth-engine', action: 'Open growth engine', icon: Search },
  { title: 'Audience & ICP Worksheet', body: 'Clarify who the business serves, the problem they pay to solve and the evidence that makes an audience worth pursuing.', category: 'Plan', href: '/growth', action: 'Define the audience', icon: Users },
  { title: 'Cash & Unit Economics Check', body: 'Review revenue, marketing spend, acquisition cost and customer value before scaling acquisition.', category: 'Measure', href: '/app/growth-center', action: 'Review economics', icon: Wallet },
  { title: 'Market Opportunity Map', body: 'Translate market observations into explicit opportunities and keep the source and date visible alongside the decision.', category: 'Discover', href: '/market', action: 'Explore opportunities', icon: Map },
]

const categories = ['All', 'Diagnose', 'Discover', 'Plan', 'Measure', 'Acquire', 'Learn', 'Decide']

export default function GrowthResources() {
  const [category, setCategory] = useState('All')
  const [query, setQuery] = useState('')
  const filteredResources = useMemo(() => resources.filter(r => (category === 'All' || r.category === category) && (!query.trim() || `${r.title} ${r.body} ${r.category}`.toLowerCase().includes(query.trim().toLowerCase()))), [category, query])

  useEffect(() => {
    captureAttribution()
    document.title = 'Business Resources, Guides & Worksheets | Avenize'
    setMeta('description', 'Practical business resources, guides, worksheets and tools for owners and teams: diagnose, discover, plan, measure and grow.')
    setCanonical(window.location.origin + window.location.pathname)
  }, [])
  return <div>
    <a href="#avenize-public-main" className="av-skip-link">Skip to main content</a>
    <main id="avenize-public-main" tabIndex={-1} className="min-h-screen bg-[var(--av-home-bg)] text-[var(--av-text)]">
    <header className="border-b border-[var(--av-border)] bg-[var(--av-surface-elevated)] backdrop-blur-xl">
      <div className="max-w-6xl mx-auto px-4 sm:px-6 py-5 flex items-center justify-between">
        <Link to="/" className="inline-flex items-center gap-2 font-semibold text-lg tracking-tight"><AvenizeMark size={28} aria-label="Avenize" /><span>Avenize</span></Link>
        <Link to="/signup" className="inline-flex min-h-10 items-center gap-2 rounded-xl px-4 text-sm font-semibold bg-[var(--av-primary)] text-[var(--av-on-primary)]">Get started <ArrowRight size={15}/></Link>
      </div>
    </header>

    <section className="max-w-6xl mx-auto px-4 sm:px-6 pt-14 pb-8">
      <p className="text-sm font-semibold uppercase tracking-[.14em] text-[var(--av-primary)]">Avenize Resources</p>
      <h1 className="mt-3 text-4xl sm:text-5xl font-semibold tracking-tight max-w-3xl">Useful business resources before you need another tool.</h1>
      <p className="mt-5 text-lg leading-8 text-[var(--av-text-secondary)] max-w-3xl">Practical worksheets, guides and operating tools for owners and teams. Start with what you know, make the next decision clearer, then connect the real business in Avenize.</p>
    </section>

    <section className="max-w-6xl mx-auto px-4 sm:px-6 pb-20">
      <div className="mb-5 flex flex-col sm:flex-row gap-3 sm:items-center sm:justify-between">
        <label className="relative flex-1 max-w-xl">
          <span className="sr-only">Search resources</span>
          <Search size={16} className="absolute left-3 top-1/2 -translate-y-1/2 text-[var(--av-text-muted)]" aria-hidden="true"/>
          <input value={query} onChange={e => setQuery(e.target.value)} placeholder="Search guides, tools and worksheets" className="w-full min-h-11 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] px-10 pr-4 text-sm outline-none focus:border-[var(--av-primary)] focus:ring-2 focus:ring-[var(--av-primary)]/15"/>
        </label>
        <span className="text-xs text-[var(--av-text-muted)]" aria-live="polite">{filteredResources.length} resource{filteredResources.length === 1 ? '' : 's'}</span>
      </div>

      <div className="flex flex-wrap gap-2 mb-7" aria-label="Resource categories">
        {categories.map(option => (
          <button
            key={option}
            type="button"
            onClick={() => setCategory(option)}
            aria-pressed={category === option}
            className={`rounded-full border px-3 py-1.5 text-xs font-medium transition ${category === option ? 'border-[var(--av-primary)] bg-[var(--av-primary-soft)] text-[var(--av-primary)]' : 'border-[var(--av-border)] bg-[var(--av-surface-elevated)] text-[var(--av-text-secondary)] hover:border-[var(--av-primary)]/40'}`}
          >
            {option}
          </button>
        ))}
      </div>

      <div className="grid md:grid-cols-2 lg:grid-cols-3 gap-5">
        {filteredResources.length ? filteredResources.map(r => {
          const Icon = r.icon
          return <Link key={r.title} to={r.href} className="av-card group p-6 hover:-translate-y-1 transition focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]">
            <div className="flex items-center justify-between gap-3">
              <div className="w-11 h-11 rounded-xl grid place-items-center bg-[var(--av-primary-soft)] text-[var(--av-primary)]"><Icon size={21}/></div>
              <span className="text-xs font-semibold uppercase tracking-[.1em] text-[var(--av-text-muted)]">{r.category}</span>
            </div>
            <h2 className="mt-5 font-semibold text-lg">{r.title}</h2>
            <p className="mt-2 text-sm leading-6 text-[var(--av-text-secondary)]">{r.body}</p>
            <span className="mt-5 inline-flex items-center gap-2 text-sm font-semibold text-[var(--av-primary)]">{r.action} <ArrowRight size={15} className="transition group-hover:translate-x-0.5"/></span>
          </Link>
        }) : (
          <div className="md:col-span-2 lg:col-span-3 av-card p-8 text-center">
            <h2 className="font-semibold text-lg">More resources are being prepared.</h2>
            <p className="mt-2 text-sm text-[var(--av-text-secondary)]">Choose another category or use the existing tools while this library grows.</p>
          </div>
        )}
      </div>

      <div className="mt-8 av-card p-6 sm:p-8">
        <p className="text-sm font-semibold uppercase tracking-[.12em] text-[var(--av-primary)]">Evidence first</p>
        <h2 className="mt-2 text-2xl font-semibold">Resources should make the next decision clearer.</h2>
        <p className="mt-3 max-w-3xl text-sm leading-6 text-[var(--av-text-secondary)]">Avenize keeps observed business activity, source-backed market observations and calculated metrics distinct. A resource can guide a decision; it should never manufacture evidence that the business does not have.</p>
        <Link to="/signup" className="mt-5 inline-flex items-center gap-2 rounded-xl px-4 min-h-10 text-sm font-semibold bg-[var(--av-primary)] text-white">Bring your business data into Avenize <ArrowRight size={15}/></Link>
      </div>
    </section>
  </main>
  <MarketingFooter />
  </div>
}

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
