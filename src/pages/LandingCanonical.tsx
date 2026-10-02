import { AvenizeMark } from '../components/AvenizeMark'
import { useState } from 'react'
import { Link } from 'react-router-dom'
import { ArrowRight, Check, Menu, X, Users, Wallet, FolderKanban, CalendarDays, ShieldCheck, Sparkles } from 'lucide-react'

const modules = [
  { name: 'Customers', icon: Users, tone: 'crm' },
  { name: 'Money', icon: Wallet, tone: 'finance' },
  { name: 'People', icon: Users, tone: 'hr' },
  { name: 'Work', icon: FolderKanban, tone: 'projects' },
]

const questions = [
  'What needs my attention?',
  'Why is it waiting?',
  'What happens next?',
]

export default function LandingCanonical() {
  const [open, setOpen] = useState(false)

  return (
    <main data-avenize-surface="public" data-avenize-perspective="see-understand-decide-act-learn-improve" className="min-h-screen bg-[var(--av-surface)] text-[var(--av-text)]">
      <header className="av-marketing-nav fixed inset-x-0 top-0 z-50" aria-label="Main navigation">
        <div className="mx-auto max-w-7xl px-4 sm:px-6">
          <div className="av-marketing-nav__inner flex items-center justify-between">
            <Link to="/" className="flex min-h-11 items-center gap-2.5" aria-label="Avenize home">
              <AvenizeMark size={36} aria-label="Avenize" className="text-[var(--av-text)]" />
              <span className="text-lg font-semibold tracking-tight">Avenize</span>
            </Link>

            <nav className="hidden items-center gap-1 lg:flex" aria-label="Primary">
              <a className="av-marketing-nav__link" href="#why">Why Avenize</a>
              <a className="av-marketing-nav__link" href="#business">Your business</a>
              <a className="av-marketing-nav__link" href="#experience">Experience</a>
              <Link className="av-marketing-nav__link" to="/pricing">Pricing</Link>
              <Link className="av-marketing-nav__link" to="/resources">Resources</Link>
            </nav>

            <div className="flex items-center gap-2">
              <Link to="/login" className="hidden min-h-11 items-center px-3 text-sm font-medium sm:inline-flex" style={{ color: 'var(--av-text-secondary)' }}>Sign in</Link>
              <Link to="/signup" className="av-marketing-nav__cta">Get started <ArrowRight size={15} /></Link>
              <button
                type="button"
                className="grid min-h-11 min-w-11 place-items-center rounded-[var(--av-radius-md)] lg:hidden"
                aria-label={open ? 'Close navigation' : 'Open navigation'}
                aria-expanded={open}
                onClick={() => setOpen(v => !v)}
              >
                {open ? <X size={20} /> : <Menu size={20} />}
              </button>
            </div>
          </div>
        </div>
        {open && (
          <div className="av-marketing-mobile-menu lg:hidden">
            <a href="#why" onClick={() => setOpen(false)}>Why Avenize</a>
            <a href="#business" onClick={() => setOpen(false)}>Your business</a>
            <a href="#experience" onClick={() => setOpen(false)}>Experience</a>
            <Link to="/pricing" onClick={() => setOpen(false)}>Pricing</Link>
            <Link to="/login" onClick={() => setOpen(false)}>Sign in</Link>
          </div>
        )}
      </header>

      <section className="av-public-hero px-4 pb-20 pt-32 sm:px-6 lg:pb-28 lg:pt-40">
        <div className="mx-auto grid max-w-7xl items-center gap-14 lg:grid-cols-[.88fr_1.12fr] lg:gap-20">
          <div>
            <p className="av-eyebrow">The Avenue for Business</p>
            <h1 className="av-hero-title">Know what matters. Move the business forward.</h1>
            <p className="av-hero-copy">
              Avenize connects customers, money, people, projects and everyday work into one understandable business view.
            </p>
            <div className="mb-5 flex flex-col gap-3 sm:flex-row">
              <Link to="/signup" className="av-primary-cta av-perspective-action">Get started <ArrowRight size={18} /></Link>
              <Link to="/pricing" className="av-secondary-cta">See pricing</Link>
            </div>
            <div className="flex flex-wrap gap-x-5 gap-y-2 text-sm" style={{ color: 'var(--av-text-secondary)' }}>
              <span className="flex items-center gap-2"><Check size={15} />Built for growing businesses</span>
              <span className="flex items-center gap-2"><ShieldCheck size={15} />Business data isolation</span>
            </div>
          </div>

          <div className="relative" data-premium-reveal>
            <div className="av-product-window">
              <div className="av-product-window__bar">
                <div className="flex gap-2" aria-hidden="true">
                  <span className="av-window-dot" /><span className="av-window-dot" /><span className="av-window-dot" />
                </div>
                <span className="text-xs font-medium" style={{ color: 'var(--av-text-secondary)' }}>Avenize · Today</span>
                <span className="text-xs" style={{ color: 'var(--av-text-secondary)' }}>Business view</span>
              </div>
              <div className="p-5 sm:p-7">
                <div className="mb-7 flex items-start justify-between gap-4">
                  <div>
                    <p className="text-xs font-medium uppercase tracking-[.14em]" style={{ color: 'var(--av-text-secondary)' }}>Good morning</p>
                    <h2 className="mt-1 text-2xl font-semibold tracking-tight sm:text-3xl">What needs your attention?</h2>
                  </div>
                  <span className="grid h-10 w-10 place-items-center rounded-full bg-[var(--av-primary-soft)] text-sm font-semibold">A</span>
                </div>

                <div className="grid gap-3 sm:grid-cols-[1.2fr_.8fr]">
                  <div className="av-product-panel">
                    <div className="mb-2 flex items-center justify-between">
                      <span className="text-sm font-semibold">Next actions</span>
                      <span className="text-xs" style={{ color: 'var(--av-text-secondary)' }}>3 items</span>
                    </div>
                    {['Approve request', 'Review project update', 'Reply to customer'].map((item, i) => (
                      <div key={item} className="av-action-row">
                        <span className="av-action-index">{i + 1}</span>
                        <span className="flex-1 text-sm">{item}</span>
                        <ArrowRight size={15} style={{ color: 'var(--av-text-secondary)' }} />
                      </div>
                    ))}
                  </div>
                  <div className="grid gap-3">
                    <div className="av-metric-card"><span>Open work</span><strong>24</strong><small>6 need attention</small></div>
                    <div className="av-metric-card av-metric-card--green"><span>On track</span><strong>18</strong><small>75% of open work</small></div>
                  </div>
                </div>

                <div className="av-explain-card">
                  <div className="mb-2 flex items-center gap-2"><Sparkles size={15} /><span className="text-sm font-semibold">Avenize explains</span></div>
                  <p className="text-sm leading-relaxed" style={{ color: 'var(--av-text-secondary)' }}>
                    This approval is waiting because it needs the next authority.
                  </p>
                </div>
              </div>
            </div>
          </div>
        </div>
      </section>

      <section id="why" className="av-public-section av-public-divider px-4 py-24 sm:px-6">
        <div className="av-perspective-surface">
          <div className="max-w-3xl">
            <p className="mb-3 text-sm font-semibold" style={{ color: 'var(--av-primary)' }}>Make the complexity invisible</p>
            <h2 className="text-4xl font-semibold tracking-tight sm:text-5xl">The system can be powerful without making you think like the system.</h2>
            <p className="mt-5 text-lg leading-relaxed" style={{ color: 'var(--av-text-secondary)' }}>
              Avenize turns business activity into context: what happened, why it matters, what needs a decision and what happens next.
            </p>
          </div>
          <div className="mt-12 grid gap-4 md:grid-cols-3">
            {questions.map((q, i) => (
              <article key={q} className="av-surface-card p-6">
                <span className="text-sm font-semibold" style={{ color: 'var(--av-text-secondary)' }}>0{i + 1}</span>
                <h3 className="mt-10 text-xl font-semibold">{q}</h3>
                <p className="mt-3 text-sm leading-relaxed" style={{ color: 'var(--av-text-secondary)' }}>
                  Avenize keeps the relationship and context close to the action.
                </p>
              </article>
            ))}
          </div>
        </div>
      </section>

      <section id="business" className="av-public-section bg-[var(--av-surface-muted)] px-4 py-24 sm:px-6">
        <div className="mx-auto max-w-6xl">
          <div className="grid gap-14 lg:grid-cols-[.75fr_1.25fr] lg:items-end">
            <div>
              <p className="mb-3 text-sm font-semibold" style={{ color: 'var(--av-primary)' }}>One connected business</p>
              <h2 className="text-4xl font-semibold tracking-tight sm:text-5xl">See the business as it actually works.</h2>
            </div>
            <p className="max-w-2xl text-lg leading-relaxed" style={{ color: 'var(--av-text-secondary)' }}>
              Customers create work. Work creates costs. People make decisions. Money records the outcome. Avenize keeps those relationships visible.
            </p>
          </div>

          <div className="mt-12 grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
            {modules.map(({ name, icon: Icon, tone }) => (
              <article key={name} className={`av-module-card av-module-card--${tone}`}>
                <Icon size={21} />
                <h3 className="mt-10 text-xl font-semibold">{name}</h3>
                <p className="mt-2 text-sm leading-relaxed" style={{ color: 'var(--av-text-secondary)' }}>
                  Connected to the work around it.
                </p>
              </article>
            ))}
          </div>

          <div className="mt-5 flex flex-wrap items-center gap-2 text-sm" style={{ color: 'var(--av-text-secondary)' }}>
            <span>Customers</span><ArrowRight size={14} /><span>Work</span><ArrowRight size={14} /><span>Decisions</span><ArrowRight size={14} /><span>Money</span><ArrowRight size={14} /><span>Insight</span>
          </div>
        </div>
      </section>

      <section id="experience" className="av-perspective-section av-public-section px-4 sm:px-6">
        <div className="av-perspective-surface grid gap-12 lg:grid-cols-2 lg:items-center">
          <div>
            <p className="mb-3 text-sm font-semibold" style={{ color: 'var(--av-primary)' }}>Designed around people</p>
            <h2 className="text-4xl font-semibold tracking-tight sm:text-5xl">Different roles. One business picture.</h2>
            <p className="mt-5 text-lg leading-relaxed" style={{ color: 'var(--av-text-secondary)' }}>
              The founder does not need the same view as finance. Finance does not need the same view as a project lead. The relationships remain connected while the experience stays focused.
            </p>
            <Link to="/signup" className="av-primary-cta av-perspective-action mt-8">Start with Avenize <ArrowRight size={18} /></Link>
          </div>

          <div className="av-perspective-panel">
            <div className="flex items-center justify-between border-b pb-4" style={{ borderColor: 'var(--av-border)' }}>
              <div>
                <p className="text-xs font-medium uppercase tracking-[.14em]" style={{ color: 'var(--av-text-secondary)' }}>Perspective</p>
                <p className="mt-1 font-semibold">Operations lead</p>
              </div>
              <CalendarDays size={20} />
            </div>
            <div className="space-y-3 py-5">
              {['2 approvals need a decision', '3 project milestones are approaching', '1 customer needs a response'].map((item) => (
                <div key={item} className="flex items-center gap-3 rounded-[var(--av-radius-md)] border p-4" style={{ borderColor: 'var(--av-border)', background: 'var(--av-surface)' }}>
                  <span className="h-2 w-2 rounded-full bg-[var(--av-primary)]" />
                  <span className="flex-1 text-sm font-medium">{item}</span>
                  <ArrowRight size={15} style={{ color: 'var(--av-text-secondary)' }} />
                </div>
              ))}
            </div>
            <div className="av-explain-card">
              <p className="text-sm font-semibold">See → Understand → Decide → Act</p>
              <p className="mt-1 text-sm" style={{ color: 'var(--av-text-secondary)' }}>The interface should make the next meaningful step obvious.</p>
            </div>
          </div>
        </div>
      </section>

      <section className="px-4 pb-28 pt-8 sm:px-6">
        <div className="av-cta-panel mx-auto max-w-6xl">
          <div>
            <p className="text-sm font-semibold opacity-70">Your business. One clear place.</p>
            <h2 className="mt-2 text-3xl font-semibold tracking-tight sm:text-4xl">Run the work. Understand the business.</h2>
          </div>
          <Link to="/signup" className="av-primary-cta">Get started <ArrowRight size={18} /></Link>
        </div>
      </section>
    </main>
  )
}
