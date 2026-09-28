import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { captureAttribution } from '../lib/attribution'
import { trackPageView } from '../lib/metaPixel'
import {
  ArrowRight, Check, Menu, X, Users, BarChart3, Briefcase, UserCheck,
  Clock, ListTodo, Calendar, MessageSquare, Shield, ChevronDown, Headphones, Network, DollarSign,
  Building2, WalletCards, Target, Sparkles, Layers3,
} from 'lucide-react'
import SarahChat from '../components/SarahChat'

const BRAND = {
  primary: 'var(--av-primary)',
  primarySoft: 'var(--av-primary-soft)',
  surface: 'var(--av-surface-muted)',
  text: 'var(--av-text)',
  textSecondary: 'var(--av-text-secondary)',
  border: 'var(--av-border)',
  success: 'var(--av-success)',
  neutral: 'var(--av-accent)',
  warm: 'var(--av-warning)',
}

const ROLE_STORIES = [
  {
    icon: Building2,
    role: 'For the person who built the business',
    title: '“I should not have to be the person holding everything together.”',
    body: 'You started the business to build something bigger than yourself. But customers, approvals, people, money and unfinished work still find their way back to you.',
    answer: 'Avenize gives you one clear picture of what is happening — without making you chase every department for an update.',
    color: BRAND.primary,
  },
  {
    icon: Target,
    role: 'For the person leading a team',
    title: '“I need to know what needs my attention — not read through everything.”',
    body: 'Your team is busy. Messages are moving. Projects are progressing. Approvals are waiting. The problem is not activity. It is knowing what matters now.',
    answer: 'Avenize brings the next important actions to you, with the context you need to make the decision.',
    color: BRAND.success,
  },
  {
    icon: UserCheck,
    role: 'For the person doing the work',
    title: '“Just tell me what I need to do.”',
    body: 'You should not need a training session to find a task, request leave, submit an expense or understand why something is waiting for you.',
    answer: 'Your Avenize experience is shaped around your role. See what matters. Tap. Act. Move on.',
    color: BRAND.neutral,
  },
  {
    icon: WalletCards,
    role: 'For finance and control',
    title: '“I need the numbers and the reason behind them.”',
    body: 'Financial activity should not live separately from the work that created it. Approvals, invoices, expenses, budgets and payments should tell one connected story.',
    answer: 'Avenize connects the financial record to the people, work and decisions behind it.',
    color: BRAND.warm,
  },
]

const CAPABILITIES = [
  { icon: ListTodo, label: 'Work & approvals', desc: 'Know what needs attention and what happens next.' },
  { icon: Users, label: 'People & teams', desc: 'Give every person a clear place in the organization.' },
  { icon: Briefcase, label: 'Customers & sales', desc: 'Turn relationships and opportunities into visible work.' },
  { icon: DollarSign, label: 'Money & finance', desc: 'Connect invoices, expenses, approvals and cash movement.' },
  { icon: Layers3, label: 'Projects & operations', desc: 'Keep jobs, milestones and field activity moving.' },
  { icon: Calendar, label: 'Meetings & time', desc: 'Bring schedules, meetings and follow-ups together.' },
  { icon: MessageSquare, label: 'Communication', desc: 'Keep conversations connected to the work.' },
  { icon: BarChart3, label: 'Business intelligence', desc: 'Turn activity into understandable signals and decisions.' },
  { icon: Shield, label: 'Controls & accountability', desc: 'Make permissions, approvals and activity explainable.' },
]

const VIEWS = [
  { title: 'Cards', desc: 'See the important pieces at a glance.', icon: Layers3 },
  { title: 'Lists', desc: 'Work through clear, focused actions.', icon: ListTodo },
  { title: 'Charts', desc: 'Understand movement and trends visually.', icon: BarChart3 },
  { title: 'Timelines', desc: 'See what happened and what comes next.', icon: Calendar },
]

// Mirrors the canonical tiers on /pricing (Pricing.tsx). Update both together.

const FAQS = [
  { q: 'Will Avenize force our organization into a fixed structure?', a: 'No. Your organization can define its own hierarchy, departments, teams, branches, committees, reporting lines and approval paths. The system should reflect how your organization actually works.' },
  { q: 'Can different people see the same information differently?', a: 'Yes. Avenize is designed around flexible representations. Depending on the data and role, people can use cards, lists, charts, timelines and other focused views. The goal is understanding, not visual complexity.' },
  { q: 'Will employees have to learn a complicated system?', a: 'The experience is designed around the person and their work. Instead of exposing every module to everyone, Avenize can bring forward the actions, conversations and information that matter to that person.' },
  { q: 'Can committees work across departments or entities?', a: 'Yes. Committees can be represented as part of the organization without forcing members to abandon their normal department or reporting relationship.' },
  { q: 'Can I start small and grow?', a: 'Yes. The pricing structure is designed to let a business begin with the essentials and move into deeper collaboration, intelligence, controls and organizational complexity as it grows.' },
]

function Navbar() {
  const [mobileOpen, setMobileOpen] = useState(false)
  const close = () => setMobileOpen(false)
  return (
    <nav className="av-marketing-nav fixed top-0 left-0 right-0 z-50" aria-label="Main navigation">
      <div className="max-w-7xl mx-auto px-4 sm:px-6">
        <div className="av-marketing-nav__inner flex items-center justify-between">
          <Link to="/" className="flex items-center gap-2.5 min-h-11" onClick={close}>
            <span className="av-marketing-logo" aria-hidden="true">A</span>
            <span className="font-semibold text-lg tracking-tight" style={{ color: BRAND.text }}>Avenize</span>
          </Link>
          <div className="hidden lg:flex items-center gap-1">
            <a href="#experience" className="av-marketing-nav__link">Why Avenize</a>
            <a href="#capabilities" className="av-marketing-nav__link">What you can run</a>
            <a href="#stories" className="av-marketing-nav__link">For your team</a>
            <a href="#pricing" className="av-marketing-nav__link">Pricing</a>
            <Link to="/resources" className="av-marketing-nav__link">Resources</Link>
            <Link to="/answers" className="av-marketing-nav__link">Answers</Link>
          </div>
          <div className="flex items-center gap-2">
            <Link to="/login" className="hidden sm:inline-flex items-center min-h-11 px-3 text-sm font-medium" style={{ color: BRAND.textSecondary }}>Sign in</Link>
            <Link to="/signup" className="av-marketing-nav__cta">Get started <ArrowRight size={15} /></Link>
            <button className="lg:hidden min-h-11 min-w-11 grid place-items-center rounded-xl" style={{ color: BRAND.text }} onClick={() => setMobileOpen(!mobileOpen)} aria-label="Toggle navigation" aria-expanded={mobileOpen}>
              {mobileOpen ? <X size={21} /> : <Menu size={21} />}
            </button>
          </div>
        </div>
      </div>
      {mobileOpen && (
        <div className="lg:hidden av-marketing-mobile-menu">
          <a href="#experience" onClick={close}>Why Avenize</a>
          <a href="#capabilities" onClick={close}>What you can run</a>
          <a href="#stories" onClick={close}>For your team</a>
          <a href="#pricing" onClick={close}>Pricing</a>
          <Link to="/resources" onClick={close}>Resources</Link>
          <Link to="/answers" onClick={close}>Answers</Link>
          <Link to="/login" onClick={close}>Sign in</Link>
        </div>
      )}
    </nav>
  )
}
function HeroSection() {
  return (
    <section className="av-public-hero av-public-section pt-32 pb-20 lg:pt-40 lg:pb-28 px-4 sm:px-6 overflow-hidden">
      <div className="max-w-7xl mx-auto">
        <div className="grid lg:grid-cols-[.9fr_1.1fr] gap-12 lg:gap-16 items-center">
          <div data-premium-reveal>
            <p className="av-eyebrow">The Avenue for Business</p>
            <h1 className="av-hero-title">Run the business from one clear place.</h1>
            <p className="av-hero-copy">Avenize connects customers, sales, money, people, projects and everyday work—so you can see what is happening, understand what needs attention and move it forward.</p>
            <div className="flex flex-col sm:flex-row gap-3 mb-5">
              <Link to="/signup" className="av-primary-cta">Get started <ArrowRight size={19} /></Link>
              <Link to="/pricing" className="av-secondary-cta">See pricing</Link>
            </div>
            <p className="text-sm leading-relaxed max-w-xl" style={{ color: BRAND.textSecondary }}>Paid plans for growing businesses · NGN and USD billing · Choose your plan before checkout</p>
            <div className="flex flex-wrap items-center gap-x-5 gap-y-2 mt-5 text-sm" style={{ color: BRAND.textSecondary }}>
              <span className="flex items-center gap-2"><Shield size={15} style={{ color: BRAND.success }} />Business data isolation</span>
              <span className="flex items-center gap-2"><Check size={15} style={{ color: BRAND.success }} />Role-based access</span>
              <span className="flex items-center gap-2"><Clock size={15} style={{ color: BRAND.success }} />Audit history</span>
            </div>
          </div>
          <div className="relative" data-premium-reveal>
            <div className="av-hero-orbit av-hero-orbit--one" />
            <div className="av-hero-orbit av-hero-orbit--two" />
            <div className="av-product-window" data-premium-card>
              <div className="av-product-window__bar">
                <div className="flex items-center gap-2"><span className="av-window-dot" /><span className="av-window-dot" /><span className="av-window-dot" /></div>
                <span className="text-xs font-medium" style={{ color: BRAND.textSecondary }}>Avenize · Business view</span>
                <span className="text-xs" style={{ color: BRAND.textSecondary }}>Today</span>
              </div>
              <div className="p-5 sm:p-7">
                <div className="flex items-start justify-between gap-4 mb-6">
                  <div><p className="text-xs uppercase tracking-[.14em]" style={{ color: BRAND.textSecondary }}>Good morning</p><p className="text-2xl sm:text-3xl font-semibold tracking-tight mt-1" style={{ color: BRAND.text }}>What needs your attention?</p></div>
                  <div className="av-avatar">D</div>
                </div>
                <div className="grid sm:grid-cols-[1.2fr_.8fr] gap-3">
                  <div className="av-product-panel">
                    <div className="flex items-center justify-between mb-2"><span className="font-semibold text-sm">Next actions</span><span className="text-xs" style={{ color: BRAND.textSecondary }}>3 items</span></div>
                    {['Approve ₦1.2M request', 'Review project update', 'Reply to customer'].map((item, i) => (
                      <div key={item} className="av-action-row" style={{ animationDelay: i * 140 + 'ms' }}>
                        <span className="av-action-index">{i + 1}</span><span className="text-sm flex-1">{item}</span><ArrowRight size={15} style={{ color: BRAND.textSecondary }} />
                      </div>
                    ))}
                  </div>
                  <div className="space-y-3">
                    <div className="av-metric-card"><span>Open work</span><strong>24</strong><small>6 need attention</small></div>
                    <div className="av-metric-card av-metric-card--green"><span>On track</span><strong>18</strong><small>75% of open work</small></div>
                  </div>
                </div>
                <div className="av-explain-card">
                  <div className="flex items-center gap-2 mb-2"><span className="av-explain-dot" /><span className="text-sm font-semibold">Avenize explains</span></div>
                  <p className="text-sm leading-relaxed" style={{ color: BRAND.textSecondary }}>This approval is waiting because it is above the team's delegated limit and has been routed to the next authority.</p>
                </div>
              </div>
            </div>
          </div>
        </div>
        <div className="av-trust-strip" data-premium-reveal><span>One business view</span><span>Sales → revenue</span><span>Work → decisions</span><span>People → accountability</span><span>Activity → insight</span></div>
      </div>
    </section>
  )
}
function StoriesSection() {
  return (
    <section id="stories" className="av-public-section av-public-divider py-24 px-4 sm:px-6 bg-white">
      <div className="max-w-6xl mx-auto">
        <div className="max-w-3xl mb-14">
          <p className="font-semibold text-sm uppercase tracking-wider mb-3" style={{ color: BRAND.primary }}>See yourself in Avenize</p>
          <h2 className="text-4xl sm:text-5xl font-bold tracking-tight mb-5" style={{ color: BRAND.text }}>One business. Different responsibilities. One connected picture.</h2>
          <p className="text-lg leading-relaxed" style={{ color: BRAND.textSecondary }}>Avenize changes what each person sees without breaking the relationships between their work and the rest of the business.</p>
        </div>
        <div className="grid md:grid-cols-2 gap-5">
          {ROLE_STORIES.map((story) => {
            const Icon = story.icon
            return (
              <article key={story.role} className="rounded-3xl p-7 sm:p-8 border hover:-translate-y-1 transition" style={{ borderColor: BRAND.border, backgroundColor: '#FCFDFE' }}>
                <div className="w-11 h-11 rounded-xl flex items-center justify-center mb-6" style={{ backgroundColor: `${story.color}12` }}><Icon size={22} style={{ color: story.color }} /></div>
                <p className="text-sm font-semibold mb-3" style={{ color: story.color }}>{story.role}</p>
                <h3 className="text-2xl font-bold leading-tight mb-4" style={{ color: BRAND.text }}>{story.title}</h3>
                <p className="leading-relaxed mb-5" style={{ color: BRAND.textSecondary }}>{story.body}</p>
                <div className="pt-5 border-t" style={{ borderColor: BRAND.border }}><p className="font-medium leading-relaxed" style={{ color: BRAND.text }}>{story.answer}</p></div>
              </article>
            )
          })}
        </div>
      </div>
    </section>
  )
}

function ExperienceSection() {
  return (
    <section id="experience" className="av-public-section av-public-divider py-24 px-4 sm:px-6" style={{ backgroundColor: BRAND.surface }}>
      <div className="max-w-6xl mx-auto">
        <div className="grid lg:grid-cols-2 gap-14 items-center">
          <div>
            <p className="font-semibold text-sm uppercase tracking-wider mb-3" style={{ color: BRAND.primary }}>The experience</p>
            <h2 className="text-4xl sm:text-5xl font-bold tracking-tight mb-5" style={{ color: BRAND.text }}>Your business can stay complex. Your view of it does not have to.</h2>
            <p className="text-lg leading-relaxed mb-7" style={{ color: BRAND.textSecondary }}>The system carries the relationships between people, customers, work and money. You get the part that matters to your role.</p>
            <div className="space-y-4">
              {['What matters to me?', 'What do I need to do?', 'Why is this waiting?', 'What happens next?'].map((q, i) => <div key={q} className="flex items-center gap-4 p-4 rounded-2xl bg-white border" style={{ borderColor: BRAND.border }}><div className="w-8 h-8 rounded-full flex items-center justify-center text-sm font-semibold" style={{ backgroundColor: BRAND.primarySoft, color: BRAND.primary }}>{i + 1}</div><span className="font-medium" style={{ color: BRAND.text }}>{q}</span></div>)}
            </div>
          </div>
          <div className="rounded-[2rem] bg-white border p-6 sm:p-8 shadow-xl" style={{ borderColor: BRAND.border }}>
            <div className="flex items-center justify-between mb-7"><div><p className="text-xs uppercase tracking-wider" style={{ color: BRAND.textSecondary }}>Your organization</p><p className="text-xl font-semibold mt-1">Operations</p></div><Network size={22} style={{ color: BRAND.primary }} /></div>
            <div className="space-y-3">
              {['Today · 4 actions need you', 'This week · 2 approvals waiting', 'Projects · 3 milestones approaching', 'People · 1 request needs review'].map((row, i) => <div key={row} className="flex items-center justify-between p-4 rounded-xl" style={{ backgroundColor: i === 0 ? '#EEF5FF' : '#F8FAFC' }}><span className="text-sm font-medium">{row}</span><ArrowRight size={16} style={{ color: BRAND.textSecondary }} /></div>)}
            </div>
            <div className="mt-6 p-4 rounded-xl border" style={{ borderColor: BRAND.border }}><div className="flex items-center gap-2 mb-2"><Sparkles size={16} style={{ color: BRAND.primary }} /><span className="text-sm font-semibold">Avenize explains</span></div><p className="text-sm leading-relaxed" style={{ color: BRAND.textSecondary }}>This approval is waiting because it is above your team's delegated limit and has been routed to the next authority.</p></div>
          </div>
        </div>
      </div>
    </section>
  )
}

function OrganizationSection() {
  return (
    <section className="py-24 px-4 sm:px-6 bg-white">
      <div className="max-w-6xl mx-auto">
        <div className="grid lg:grid-cols-[.8fr_1.2fr] gap-14 items-center">
          <div className="rounded-[2rem] p-6 bg-slate-950 text-white shadow-xl">
            <p className="text-xs uppercase tracking-wider text-white/50 mb-6">Your organization</p>
            <div className="flex justify-center"><div className="px-5 py-3 rounded-xl bg-white/10 border border-white/10 text-sm font-semibold">Board / Leadership</div></div>
            <div className="h-8 w-px bg-white/15 mx-auto" />
            <div className="grid grid-cols-2 gap-3"><div className="p-4 rounded-xl bg-white/10 border border-white/10 text-sm">Operations</div><div className="p-4 rounded-xl bg-white/10 border border-white/10 text-sm">Finance</div></div>
            <div className="h-8 w-px bg-white/15 mx-auto" />
            <div className="p-4 rounded-xl bg-[var(--av-primary-soft)]/20 border border-blue-400/20 text-sm">Procurement Committee · cross-functional</div>
          </div>
          <div>
            <p className="font-semibold text-sm uppercase tracking-wider mb-3" style={{ color: BRAND.primary }}>Your shape. Your rules.</p>
            <h2 className="text-4xl sm:text-5xl font-bold tracking-tight mb-5" style={{ color: BRAND.text }}>Your organization is not a template.</h2>
            <p className="text-lg leading-relaxed mb-7" style={{ color: BRAND.textSecondary }}>Different businesses organize responsibility differently. Build your own hierarchy, departments, branches, teams and committees. Keep a person's real reporting relationship while giving them the additional responsibilities they need.</p>
            <div className="grid sm:grid-cols-2 gap-3">{['Custom hierarchy', 'Departments & teams', 'Branches & entities', 'Committees', 'Reporting lines', 'Approval authority'].map(x => <div key={x} className="flex items-center gap-2 text-sm font-medium"><Check size={17} style={{ color: BRAND.success }} />{x}</div>)}</div>
          </div>
        </div>
      </div>
    </section>
  )
}

function RepresentationSection() {
  const [selected, setSelected] = useState(0)
  const SelectedIcon = VIEWS[selected].icon
  return (
    <section className="py-24 px-4 sm:px-6" style={{ backgroundColor: BRAND.surface }}>
      <div className="max-w-6xl mx-auto">
        <div className="text-center max-w-3xl mx-auto mb-12">
          <p className="font-semibold text-sm uppercase tracking-wider mb-3" style={{ color: BRAND.primary }}>Flexible understanding</p>
          <h2 className="text-4xl sm:text-5xl font-bold tracking-tight mb-5" style={{ color: BRAND.text }}>Your data should make sense to you.</h2>
          <p className="text-lg leading-relaxed" style={{ color: BRAND.textSecondary }}>Not everyone thinks in charts. Not everyone wants a table. Choose the representation that helps you understand the information and act on it.</p>
        </div>
        <div className="grid lg:grid-cols-[.8fr_1.2fr] gap-6 max-w-5xl mx-auto">
          <div className="rounded-3xl bg-white border p-3" style={{ borderColor: BRAND.border }}>{VIEWS.map((view, i) => { const Icon = view.icon; return <button key={view.title} onClick={() => setSelected(i)} className="w-full text-left p-4 rounded-2xl mb-1 last:mb-0 transition" style={{ backgroundColor: selected === i ? BRAND.primarySoft : 'transparent' }}><div className="flex gap-3 items-center"><Icon size={19} style={{ color: selected === i ? BRAND.primary : BRAND.textSecondary }} /><div><p className="font-semibold text-sm">{view.title}</p><p className="text-xs mt-0.5" style={{ color: BRAND.textSecondary }}>{view.desc}</p></div></div></button> })}</div>
          <div className="rounded-3xl bg-white border p-6 sm:p-8 min-h-[280px]" style={{ borderColor: BRAND.border }}>
            <div className="flex items-center justify-between mb-7"><div><p className="text-xs uppercase tracking-wider" style={{ color: BRAND.textSecondary }}>Business performance</p><p className="text-2xl font-semibold mt-1">{VIEWS[selected].title} view</p></div><div className="w-10 h-10 rounded-xl flex items-center justify-center" style={{ backgroundColor: BRAND.primarySoft }}><SelectedIcon size={20} style={{ color: BRAND.primary }} /></div></div>
            <div className="grid grid-cols-3 gap-3 mb-5"><div className="p-4 rounded-2xl bg-slate-50"><p className="text-xs">Open work</p><p className="text-2xl font-semibold mt-2">24</p></div><div className="p-4 rounded-2xl bg-slate-50"><p className="text-xs">On track</p><p className="text-2xl font-semibold mt-2">18</p></div><div className="p-4 rounded-2xl bg-slate-50"><p className="text-xs">Needs you</p><p className="text-2xl font-semibold mt-2">3</p></div></div>
            <div className="h-20 rounded-2xl flex items-end gap-2 p-4 bg-slate-50">{[35, 58, 46, 72, 61, 82, 70, 91, 76].map((h, i) => <div key={i} className="flex-1 rounded-t-md" style={{ height: `${h}%`, background: '#111' }} />)}</div>
          </div>
        </div>
      </div>
    </section>
  )
}

function CapabilitiesSection() {
  return (
    <section id="capabilities" className="av-public-section av-public-divider py-24 px-4 sm:px-6 bg-white">
      <div className="max-w-6xl mx-auto">
        <div className="max-w-3xl mb-12"><p className="font-semibold text-sm uppercase tracking-wider mb-3" style={{ color: BRAND.primary }}>One connected business</p><h2 className="text-4xl sm:text-5xl font-bold tracking-tight mb-5" style={{ color: BRAND.text }}>The work stays connected, even when the functions are different.</h2><p className="text-lg" style={{ color: BRAND.textSecondary }}>Start with what your business needs. Keep the relationships that make the whole business easier to understand.</p></div>
        <div className="grid sm:grid-cols-2 lg:grid-cols-3 gap-4">{CAPABILITIES.map(c => { const Icon = c.icon; return <div key={c.label} className="p-5 rounded-2xl border hover:shadow-md transition" style={{ borderColor: BRAND.border, backgroundColor: '#FCFDFE' }}><div className="w-10 h-10 rounded-xl flex items-center justify-center mb-4" style={{ backgroundColor: BRAND.primarySoft }}><Icon size={19} style={{ color: BRAND.primary }} /></div><p className="font-semibold mb-1">{c.label}</p><p className="text-sm leading-relaxed" style={{ color: BRAND.textSecondary }}>{c.desc}</p></div> })}</div>
      </div>
    </section>
  )
}

function PricingSection() {
  const plans = ['Starter', 'Team', 'Business', 'Pro', 'Scale']
  return (
    <section id="pricing" className="av-public-section av-public-divider py-24 px-4 sm:px-6" style={{ backgroundColor: BRAND.surface }}>
      <div className="max-w-5xl mx-auto">
        <div className="text-center max-w-3xl mx-auto mb-10">
          <p className="font-semibold text-sm uppercase tracking-wider mb-3" style={{ color: BRAND.primary }}>Choose your starting point</p>
          <h2 className="text-4xl sm:text-5xl font-bold tracking-tight mb-5" style={{ color: BRAND.text }}>Choose the level of business you need to run.</h2>
          <p className="text-lg leading-relaxed" style={{ color: BRAND.textSecondary }}>Five plans cover different stages of organizational complexity. See current prices, currencies, billing cycles and what is included on the dedicated pricing page.</p>
        </div>
        <div className="grid grid-cols-2 sm:grid-cols-5 gap-3 mb-8">
          {plans.map((plan) => <div key={plan} className="rounded-2xl bg-white border p-4 text-center" style={{ borderColor: BRAND.border }}><p className="font-semibold text-sm" style={{ color: BRAND.text }}>{plan}</p><p className="text-xs mt-1" style={{ color: BRAND.textSecondary }}>View plan</p></div>)}
        </div>
        <div className="flex flex-col sm:flex-row items-center justify-center gap-3">
          <Link to="/pricing" className="inline-flex items-center justify-center gap-2 px-7 py-4 rounded-xl text-white font-semibold shadow-sm hover:shadow-lg transition" style={{ backgroundColor: BRAND.primary }}>See pricing <ArrowRight size={18} /></Link>
          <Link to="/signup" className="inline-flex items-center justify-center px-7 py-4 rounded-xl font-semibold border bg-white hover:bg-slate-50 transition" style={{ color: BRAND.text, borderColor: BRAND.border }}>Get started</Link>
        </div>
        <p className="text-center text-sm mt-6" style={{ color: BRAND.textSecondary }}>Pricing is maintained centrally so the amount you see at checkout matches the commercial catalog.</p>
      </div>
    </section>
  )
}

function FAQSection() {
  const [open, setOpen] = useState<number | null>(null)
  return <section className="py-24 px-4 sm:px-6 bg-white"><div className="max-w-3xl mx-auto"><div className="text-center mb-12"><p className="font-semibold text-sm uppercase tracking-wider mb-3" style={{ color: BRAND.primary }}>Before you start</p><h2 className="text-4xl font-bold" style={{ color: BRAND.text }}>Questions you may be asking.</h2></div><div className="space-y-3">{FAQS.map((faq, i) => <div key={faq.q} className="rounded-2xl border p-5" style={{ borderColor: BRAND.border }}><button className="w-full min-h-11 flex items-center justify-between text-left gap-4" onClick={() => setOpen(open === i ? null : i)} aria-expanded={open === i}><span className="font-semibold">{faq.q}</span><ChevronDown size={19} className={`shrink-0 transition-transform ${open === i ? 'rotate-180' : ''}`} /></button>{open === i && <p className="mt-4 text-sm leading-relaxed pr-8" style={{ color: BRAND.textSecondary }}>{faq.a}</p>}</div>)}</div></div></section>
}

function FinalCTA() {
  return <section className="py-24 px-4 sm:px-6 overflow-hidden" style={{ backgroundColor: '#101827' }}><div className="max-w-4xl mx-auto text-center"><div className="w-12 h-12 rounded-2xl flex items-center justify-center mx-auto mb-7" style={{ background: '#111' }}><span className="text-white font-bold text-xl">A</span></div><h2 className="text-4xl sm:text-5xl font-bold text-white tracking-tight mb-5">Stop holding the whole business in your head.</h2><p className="text-lg leading-relaxed max-w-2xl mx-auto mb-9" style={{ color: 'rgba(255,255,255,.72)' }}>Bring the work, people, customers and money into one connected view—and give each person the context they need to move forward.</p><Link to="/signup" className="inline-flex items-center gap-2 px-8 py-4 rounded-xl text-white font-semibold text-lg shadow-lg hover:-translate-y-0.5 transition" style={{ backgroundColor: BRAND.primary }}>Get started <ArrowRight size={20} /></Link><div className="flex flex-wrap items-center justify-center gap-6 mt-7 text-sm" style={{ color: 'rgba(255,255,255,.58)' }}><span className="flex items-center gap-2"><Shield size={15} />Secure by design</span><span className="flex items-center gap-2"><Clock size={15} />Set up in minutes</span><span className="flex items-center gap-2"><Headphones size={15} />Human support</span></div></div></section>
}

function Footer() {
  return <footer className="py-12 px-4 sm:px-6" style={{ backgroundColor: BRAND.surface }}><div className="max-w-6xl mx-auto flex flex-col md:flex-row gap-6 items-center justify-between"><div className="flex items-center gap-2"><div className="w-9 h-9 rounded-xl flex items-center justify-center" style={{ background: '#111' }}><span className="text-white font-bold">A</span></div><span className="font-semibold">Avenize</span></div><div className="flex flex-wrap justify-center gap-5 text-sm" style={{ color: BRAND.textSecondary }}><Link to="/privacy" className="inline-flex items-center min-h-11 px-2 -mx-2">Privacy</Link><Link to="/terms" className="inline-flex items-center min-h-11 px-2 -mx-2">Terms</Link><Link to="/contact" className="inline-flex items-center min-h-11 px-2 -mx-2">Contact</Link></div><div className="text-sm text-center md:text-right" style={{ color: BRAND.textSecondary }}><p>© 2026 Avenize.</p><p className="mt-1">Built for businesses that are ready to run with clarity.</p></div></div></footer>
}

export default function LandingEnhanced() {
  // Public marketing surface: page view for the ads funnel.
  useEffect(() => { trackPageView() }, [])

  // B14 attribution: capture UTM/referrer provenance on the public surface so
  // a later signup can be connected back to its discovery source.
  captureAttribution()
  return <div className="avenize-public-shell min-h-screen bg-white"><Navbar /><main><HeroSection /><StoriesSection /><ExperienceSection /><OrganizationSection /><RepresentationSection /><CapabilitiesSection /><PricingSection /><FAQSection /><FinalCTA /></main><Footer /><SarahChat /></div>
}
