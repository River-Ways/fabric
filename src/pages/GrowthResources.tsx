import { ArrowRight, BookOpen, Calculator, CheckCircle2, FileText, Lightbulb, Target } from 'lucide-react'
import { Link } from 'react-router-dom'

const resources = [
  { title: 'Business Health Check', body: 'A five-question visibility check across cash, sales, customers, people and execution.', href: '/growth', icon: CheckCircle2 },
  { title: 'Business Metrics Toolkit', body: 'Calculate margin, break-even, ROI, runway, conversion and customer value using the numbers you already know.', href: '/growth', icon: Calculator },
  { title: 'Business Operating System Guide', body: 'A plain-language guide to connecting customers, work, people and money in one operating view.', href: '/answers/business-operating-system', icon: BookOpen },
  { title: 'Decision Clarity Checklist', body: 'Before making a major decision, check the evidence, owner, dependencies, timing and expected business effect.', href: '/signup', icon: Target },
  { title: 'Growth Planning Worksheet', body: 'Turn a growth idea into a measurable plan with audience, problem, channel, action and outcome.', href: '/signup', icon: FileText },
  { title: 'Market Questions Library', body: 'A practical set of questions for understanding customers, competitors, demand and changing market conditions.', href: '/signup', icon: Lightbulb },
]

export default function GrowthResources() {
  return <main className="min-h-screen bg-[var(--av-home-bg)] text-[var(--av-text)]">
    <header className="border-b border-[var(--av-border)] bg-white/85 backdrop-blur-xl"><div className="max-w-6xl mx-auto px-4 sm:px-6 py-5 flex items-center justify-between"><Link to="/" className="font-semibold text-lg">Avenize</Link><Link to="/signup" className="inline-flex min-h-10 items-center gap-2 rounded-xl px-4 text-sm font-semibold bg-[var(--av-primary)] text-white">Get started <ArrowRight size={15}/></Link></div></header>
    <section className="max-w-6xl mx-auto px-4 sm:px-6 pt-14 pb-10"><p className="text-sm font-semibold uppercase tracking-[.14em] text-[var(--av-primary)]">Avenize Resources</p><h1 className="mt-3 text-4xl sm:text-5xl font-semibold tracking-tight max-w-3xl">Useful business resources before you need another tool.</h1><p className="mt-5 text-lg leading-8 text-[var(--av-text-secondary)] max-w-3xl">Practical worksheets, guides and tools for owners and teams. Start with what you know, make the next decision clearer, then connect the real business in Avenize.</p></section>
    <section className="max-w-6xl mx-auto px-4 sm:px-6 pb-20"><div className="grid md:grid-cols-2 lg:grid-cols-3 gap-5">{resources.map(r=>{const Icon=r.icon;return <Link key={r.title} to={r.href} className="av-card p-6 hover:-translate-y-1 transition"><div className="w-11 h-11 rounded-xl grid place-items-center bg-[var(--av-primary-soft)] text-[var(--av-primary)]"><Icon size={21}/></div><h2 className="mt-5 font-semibold text-lg">{r.title}</h2><p className="mt-2 text-sm leading-6 text-[var(--av-text-secondary)]">{r.body}</p><span className="mt-5 inline-flex items-center gap-2 text-sm font-semibold text-[var(--av-primary)]">Open resource <ArrowRight size={15}/></span></Link>})}</div></section>
  </main>
}
