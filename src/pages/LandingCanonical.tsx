import { AvenizeMark } from '../components/AvenizeMark'
import MarketingFooter from '../components/MarketingFooter'
import { useEffect, useRef, useState, type KeyboardEvent } from 'react'
import { Link } from 'react-router-dom'
import {
  ArrowRight, Check, Menu, X, Users, Wallet, FolderKanban, UserRound,
  BriefcaseBusiness, CircleDollarSign, ShieldCheck, Sparkles, Eye,
  Brain, GitBranch, Play, Lightbulb,
} from 'lucide-react'

const perspectives = [
  { name: 'See', icon: Eye, headline: 'See what is happening.', copy: 'Avenize brings the signals together before you have to chase them.', cards: ['Illustrative: decisions awaiting review', 'Illustrative: customer response due', 'Illustrative: project needs attention'] },
  { name: 'Understand', icon: Brain, headline: 'Understand why it matters.', copy: 'Relationships and context stay attached to the work, so the signal has a reason.', cards: ['Approval → next authority', 'Customer → open request', 'Project → cost exposure'] },
  { name: 'Decide', icon: Lightbulb, headline: 'Decide with the whole picture.', copy: 'See the people, money, work and customer context behind the decision.', cards: ['Example owner: Operations', 'Example impact: review cost exposure', 'Example deadline: upcoming'] },
  { name: 'Act', icon: Play, headline: 'Act on the next meaningful step.', copy: 'The interface gets out of the way and puts the right action in reach.', cards: ['Approve request', 'Assign owner', 'Reply to customer'] },
  { name: 'Learn', icon: Sparkles, headline: 'Learn from what happened.', copy: 'Outcomes become context for the next decision instead of disappearing into history.', cards: ['Cycle time improved', 'Risk reduced', 'Customer retained'] },
  { name: 'Improve', icon: GitBranch, headline: 'Improve the way the business runs.', copy: 'Patterns become better decisions, better work and better results.', cards: ['Faster approvals', 'Clearer ownership', 'Better forecasting'] },
]

const modules = [
  { name: 'Customers', icon: Users, tone: 'crm', copy: 'Relationships, requests and revenue context.' },
  { name: 'Money', icon: Wallet, tone: 'finance', copy: 'Cash, costs and financial decisions connected.' },
  { name: 'People', icon: UserRound, tone: 'people', copy: 'Owners, roles and accountability around the work.' },
  { name: 'Work', icon: FolderKanban, tone: 'work', copy: 'Projects, tasks and execution in context.' },
]

const roles = [
  ['Founder', 'See the state of the business.', 'Know what deserves your attention without opening five systems.'],
  ['Finance', 'Know where the money is moving.', 'Connect transactions, commitments and decisions to the work creating them.'],
  ['Operations', 'Keep the business moving.', 'Make ownership, dependencies and next actions visible.'],
]

const mapNodes = [
  { key: 'customer', label: 'Customer', title: 'Example customer', detail: 'Illustrative request · opportunity context' },
  { key: 'work', label: 'Work', title: 'Implementation', detail: '3 milestones · 1 at risk' },
  { key: 'people', label: 'People', title: 'Operations team', detail: 'Example owner · pending decisions' },
  { key: 'money', label: 'Money', title: 'Financial outcome', detail: 'Illustrative invoice · due date' },
]

function useReveal() {
  useEffect(() => {
    const nodes = Array.from(document.querySelectorAll<HTMLElement>('[data-home-reveal]'))
    if (!('IntersectionObserver' in window)) {
      nodes.forEach((node) => { node.dataset.visible = 'true' })
      return
    }
    const observer = new IntersectionObserver((entries) => {
      entries.forEach((entry) => {
        if (entry.isIntersecting) {
          (entry.target as HTMLElement).dataset.visible = 'true'
          observer.unobserve(entry.target)
        }
      })
    }, { threshold: 0.14 })
    nodes.forEach((node) => observer.observe(node))
    return () => observer.disconnect()
  }, [])
}

export default function LandingCanonical() {
  const [open, setOpen] = useState(false)
  const [perspective, setPerspective] = useState(0)
  const [selectedMapNode, setSelectedMapNode] = useState('customer')
  const perspectiveTabRefs = useRef<Array<HTMLButtonElement | null>>([])
  useReveal()

  const activePerspective = perspectives[perspective]

  // Roving-tab keyboard model for the perspective tablist (WAI-ARIA tabs):
  // only the active tab is tabbable; arrows/Home/End move selection + focus.
  const handlePerspectiveKeyDown = (event: KeyboardEvent<HTMLButtonElement>, index: number) => {
    let nextIndex = index
    if (event.key === 'ArrowRight' || event.key === 'ArrowDown') nextIndex = (index + 1) % perspectives.length
    else if (event.key === 'ArrowLeft' || event.key === 'ArrowUp') nextIndex = (index - 1 + perspectives.length) % perspectives.length
    else if (event.key === 'Home') nextIndex = 0
    else if (event.key === 'End') nextIndex = perspectives.length - 1
    else return
    event.preventDefault()
    setPerspective(nextIndex)
    perspectiveTabRefs.current[nextIndex]?.focus()
  }

  return (
    <main data-avenize-surface="public" className="av-home-excellence min-h-screen">
      <header className="av-home-nav" aria-label="Main navigation">
        <div className="av-home-nav__inner">
          <Link to="/" className="av-home-nav__brand" aria-label="Avenize home">
            <span className="av-home-nav__brand-mark"><AvenizeMark size={30} aria-label="Avenize" /></span>
            <span className="av-home-nav__brand-name">AVENIZE</span>
            <span className="av-home-nav__brand-type">BUSINESS OS</span>
          </Link>
          <nav className="av-home-nav__primary" aria-label="Primary">
            <a href="#why"><b>01</b> Why Avenize</a>
            <a href="#business"><b>02</b> Business in motion</a>
            <a href="#experience"><b>03</b> Perspectives</a>
            <Link to="/pricing"><b>04</b> Pricing</Link>
          </nav>
          <div className="av-home-nav__actions">
            <span className="av-home-nav__status"><i /> Live operating system</span>
            <Link to="/login" className="av-home-nav__login">Sign in</Link>
            <Link to="/signup" className="av-home-nav__cta">Enter Avenize <ArrowRight size={16} /></Link>
            <button type="button" className="av-home-nav__menu" aria-label={open ? 'Close navigation' : 'Open navigation'} aria-expanded={open} onClick={() => setOpen(v => !v)}>
              {open ? <X size={21} /> : <Menu size={21} />}
            </button>
          </div>
        </div>
        {open && (
          <div className="av-home-nav__mobile">
            <div className="av-home-nav__mobile-intro"><span>AVENIZE</span><small>Business Operating System</small></div>
            {[
              ['#why', '01', 'Why Avenize'],
              ['#business', '02', 'Business in motion'],
              ['#experience', '03', 'Perspectives'],
            ].map(([href, number, label]) => <a key={href} href={href} onClick={() => setOpen(false)}><b>{number}</b><span>{label}</span><ArrowRight size={16} /></a>)}
            <Link to="/pricing"><b>04</b><span>Pricing</span><ArrowRight size={16} /></Link>
            <div className="av-home-nav__mobile-actions"><Link to="/login">Sign in</Link><Link to="/signup">Enter Avenize <ArrowRight size={15} /></Link></div>
          </div>
        )}
      </header>

      <section className="av-home-hero">
        <div className="mx-auto grid w-full max-w-7xl items-center gap-8 px-4 sm:px-6 lg:grid-cols-[.92fr_1.08fr] lg:gap-4">
          <div className="av-home-hero__grid" data-home-reveal>
            <p className="av-home-kicker">The Avenue for Business · The Business Operating System</p>
            <h1 className="av-home-title">Your business is connected.<br /><em>Now make it clear.</em></h1>
            <p className="av-home-copy">Avenize brings customers, money, people and work into one operating picture — so you can see what matters, understand why, decide faster and move the business forward.</p>
            <div className="av-home-actions">
              <Link to="/signup" className="av-home-primary">Start with Avenize <ArrowRight size={18} /></Link>
              <a href="#business" className="av-home-secondary">See the business in motion <ArrowRight size={17} /></a>
            </div>
            <div className="av-home-proof" aria-label="Avenize benefits">
              <span><Check size={14} />Built for doers who want better results</span>
              <span><ShieldCheck size={14} />Workspace data stays separate</span>
            </div>
          </div>

          <div className="av-business-stage" aria-label="Illustrative view of how Avenize connects business information">
            <div className="av-business-stage__halo" aria-hidden="true" />
            <div className="av-business-stage__ring" aria-hidden="true" />
            <div className="av-flow-line av-flow-line--a" aria-hidden="true" />
            <div className="av-flow-line av-flow-line--b" aria-hidden="true" />
            <div className="av-flow-line av-flow-line--c" aria-hidden="true" />
            <div className="av-flow-line av-flow-line--d" aria-hidden="true" />
            <div className="av-flow-node av-flow-node--customer"><b><Users size={15} /></b>Customer</div>
            <div className="av-flow-node av-flow-node--work"><b><BriefcaseBusiness size={15} /></b>Work</div>
            <div className="av-flow-node av-flow-node--people"><b><UserRound size={15} /></b>People</div>
            <div className="av-flow-node av-flow-node--money"><b><CircleDollarSign size={15} /></b>Money</div>
            <div className="av-business-core">
              <div className="av-business-core__top"><span>Avenize</span><span className="av-business-core__mark"><AvenizeMark size={23} /></span></div>
              <div>
                <div className="av-business-core__title">One operating picture.</div>
                <div className="av-business-core__state mt-4"><i />Illustrative workspace view</div>
              </div>
            </div>
          </div>
        </div>
        <div className="av-scroll-cue" aria-hidden="true">Scroll to see the connection</div>
      </section>

      <section className="border-y border-black/10 bg-white/80" aria-label="Avenize product principles">
        <div className="mx-auto grid max-w-7xl gap-4 px-4 py-5 text-sm sm:grid-cols-2 sm:px-6 lg:grid-cols-4">
          <p className="flex items-center gap-2 text-[var(--av-text-muted)]"><Check size={15} className="shrink-0" /> One connected workspace</p>
          <p className="flex items-center gap-2 text-[var(--av-text-muted)]"><Check size={15} className="shrink-0" /> Role-aware business context</p>
          <p className="flex items-center gap-2 text-[var(--av-text-muted)]"><Check size={15} className="shrink-0" /> Clear ownership and next steps</p>
          <p className="flex items-center gap-2 text-[var(--av-text-muted)]"><Check size={15} className="shrink-0" /> Built for growing businesses</p>
        </div>
      </section>

      <section className="av-home-section av-home-section--soft" aria-labelledby="business-problem-title">
        <div className="mx-auto grid max-w-7xl gap-10 px-4 sm:px-6 lg:grid-cols-[.9fr_1.1fr] lg:items-center">
          <div data-home-reveal>
            <p className="av-home-eyebrow">The problem</p>
            <h2 id="business-problem-title" className="av-home-section-title">Your business is one. Your tools shouldn't pull it apart.</h2>
            <p className="av-home-section-copy">Customer conversations live in one place. Tasks sit somewhere else. Finance has a different version of events. The work is connected — but the information often isn't.</p>
          </div>
          <div className="grid gap-3 sm:grid-cols-2" data-home-reveal>
            {[
              ['Scattered information', 'Important context is spread across chats, spreadsheets and separate apps.'],
              ['Unclear ownership', 'People are busy, but the next responsible person is not always obvious.'],
              ['Late visibility', 'Problems surface after a deadline, customer issue or cash decision has become urgent.'],
              ['Disconnected decisions', 'Teams make local decisions without seeing their impact on the rest of the business.'],
            ].map(([title, copy], index) => <article key={title} className="rounded-2xl border border-black/10 bg-white p-5">
              <span className="text-xs font-semibold tracking-widest text-[var(--av-text-muted)]">0{index + 1}</span>
              <h3 className="mt-5 text-lg font-semibold">{title}</h3>
              <p className="mt-2 text-sm leading-6 text-[var(--av-text-muted)]">{copy}</p>
            </article>)}
          </div>
        </div>
      </section>

      <section id="why" className="av-home-section">
        <div className="mx-auto max-w-7xl px-4 sm:px-6">
          <div data-home-reveal>
            <p className="av-home-eyebrow">The Avenize difference</p>
            <h2 className="av-home-section-title">Stop managing systems.<br />Start understanding the business.</h2>
            <p className="av-home-section-copy">Most business software gives you places to put information. Avenize gives you the relationships between that information — and makes the next meaningful move visible.</p>
          </div>

          <div className="av-perspective-loop" data-home-reveal>
            <div className="av-perspective-tabs" role="tablist" aria-label="Avenize perspective loop">
              {perspectives.map((item, index) => {
                const Icon = item.icon
                return (
                  <button key={item.name} ref={(node) => { perspectiveTabRefs.current[index] = node }} id={`perspective-tab-${index}`} type="button" role="tab" aria-selected={perspective === index} aria-controls="perspective-panel" tabIndex={perspective === index ? 0 : -1} className="av-perspective-tab" data-active={perspective === index} onClick={() => setPerspective(index)} onKeyDown={(event) => handlePerspectiveKeyDown(event, index)}>
                    <span className="av-perspective-tab__num">0{index + 1}</span><Icon size={15} /><span className="av-perspective-tab__label">{item.name}</span>
                  </button>
                )
              })}
            </div>
            <div id="perspective-panel" className="av-perspective-display" role="tabpanel" aria-labelledby={`perspective-tab-${perspective}`} tabIndex={0} aria-live="polite">
              <div className="av-perspective-display__bar"><span>Avenize perspective</span><span>{activePerspective.name}</span></div>
              <div className="av-perspective-display__body">
                <p className="av-home-eyebrow">{activePerspective.name}</p>
                <h3 className="av-perspective-display__headline">{activePerspective.headline}</h3>
                <p className="mt-5 max-w-2xl text-sm leading-relaxed text-[var(--av-text-muted)]">{activePerspective.copy}</p>
                <div className="av-perspective-display__cards">
                  {activePerspective.cards.map((card) => <div className="av-perspective-mini" key={card}><strong>{card}</strong><span>Context stays attached to the action.</span></div>)}
                </div>
              </div>
            </div>
          </div>
        </div>
      </section>

      <section id="business" className="av-home-section av-home-section--dark">
        <div className="mx-auto max-w-7xl px-4 sm:px-6">
          <div data-home-reveal>
            <p className="av-home-eyebrow">The business in motion</p>
            <h2 className="av-home-section-title">Customer → Work → People → Money → Decision → Result.</h2>
            <p className="av-home-section-copy">Avenize does not put your business into disconnected boxes. It shows the chain of cause and effect that makes the business move.</p>
          </div>

          <div className="av-business-map" data-home-reveal aria-label="Illustrative connected business map">
            <svg className="av-map-svg" viewBox="0 0 1000 580" preserveAspectRatio="none" aria-hidden="true">
              <path className="av-map-path" d="M180 125 C330 125 350 260 500 290 C650 320 690 140 820 135" />
              <path className="av-map-path" d="M170 465 C320 465 355 340 500 290 C650 240 680 440 830 450" />
              <path className="av-map-path av-map-path--gold" d="M180 125 C330 125 350 260 500 290 C650 320 690 140 820 135" />
              <path className="av-map-path av-map-path--gold" d="M170 465 C320 465 355 340 500 290 C650 240 680 440 830 450" />
            </svg>
            {mapNodes.map((node) => <button key={node.key} type="button" aria-pressed={selectedMapNode === node.key} onClick={() => setSelectedMapNode(node.key)} className={`av-map-node av-map-node--${node.key}`} data-selected={selectedMapNode === node.key}>
              <small>{node.label}<span className="av-map-node__hint">{selectedMapNode === node.key ? 'Selected' : 'Explore'}</span></small><strong>{node.title}</strong><span>{node.detail}</span>
            </button>)}
            <button type="button" aria-pressed={selectedMapNode === 'decision'} onClick={() => setSelectedMapNode('decision')} className="av-map-node av-map-node--decision" data-selected={selectedMapNode === 'decision'}><small>Decision<span className="av-map-node__hint">{selectedMapNode === 'decision' ? 'Selected' : 'Explore'}</span></small><strong>Approve the next move</strong><span>Avenize connects the customer, owner, work and money before the decision.</span></button>
            <div className="av-map-insight" aria-live="polite">
              <span className="av-map-insight__label"><Sparkles size={13} /> CONNECTION INSIGHT</span>
              <strong>{selectedMapNode === 'customer' ? 'Every relationship has a next move.' : selectedMapNode === 'work' ? 'Projects reveal their dependencies.' : selectedMapNode === 'people' ? 'Accountability travels with the work.' : selectedMapNode === 'money' ? 'Financial impact stays connected.' : 'Decisions use the whole picture.'}</strong>
              <p>{selectedMapNode === 'customer' ? 'Explore how a customer request connects to delivery, ownership and revenue.' : selectedMapNode === 'work' ? 'Follow milestones, blockers and owners without losing the customer context.' : selectedMapNode === 'people' ? 'See who owns the action, who approves it and what happens next.' : selectedMapNode === 'money' ? 'Connect invoices, commitments and costs to the work that created them.' : 'Bring customer, delivery, people and financial context into one decision.'}</p>
            </div>
          </div>

          <div className="av-module-grid" data-home-reveal>
            {modules.map(({ name, icon: Icon, tone, copy }) => <article key={name} className={`av-module-tile av-module-tile--${tone}`}><div className="av-module-tile__icon"><Icon size={19} /></div><h3>{name}</h3><p>{copy}</p></article>)}
          </div>
        </div>
      </section>

      <section id="experience" className="av-home-section av-home-section--soft">
        <div className="mx-auto max-w-7xl px-4 sm:px-6">
          <div data-home-reveal>
            <p className="av-home-eyebrow">One business. Different perspectives.</p>
            <h2 className="av-home-section-title">Everyone sees what matters to them.<br />Nobody loses the bigger picture.</h2>
            <p className="av-home-section-copy">A founder, finance lead and operations lead should not have identical screens. They should have the same truth, shaped around the decisions they own.</p>
          </div>
          <div className="av-role-grid" data-home-reveal>
            {roles.map(([role, title, copy]) => <article className="av-role-card" key={role}><span>{role}</span><h3>{title}</h3><p>{copy}</p></article>)}
          </div>
        </div>
      </section>


      <section className="av-home-section av-home-section--soft" aria-labelledby="real-businesses-title">
        <div className="mx-auto max-w-7xl px-4 sm:px-6">
          <div className="grid gap-4 lg:grid-cols-[.8fr_1.2fr] lg:items-end" data-home-reveal>
            <div><p className="av-home-eyebrow">Built around real work</p><h2 id="real-businesses-title" className="av-home-section-title">For the people moving business forward.</h2></div>
            <p className="av-home-section-copy">Behind every customer, project and financial decision are people doing the work. Avenize gives them a clearer way to work together.</p>
          </div>
          <div className="mt-8 grid gap-5 md:grid-cols-3" data-home-reveal>
            <figure className="overflow-hidden rounded-2xl border border-black/10 bg-white shadow-sm"><img src="https://images.pexels.com/photos/30688591/pexels-photo-30688591.jpeg?auto=compress&cs=tinysrgb&w=1000" alt="Two professionals discussing work in a modern Lagos office" loading="lazy" decoding="async" width="1000" height="667" className="h-56 w-full object-cover" /><figcaption className="p-4"><p className="font-semibold text-[var(--av-text)]">See the whole business</p><p className="mt-1 text-sm leading-6 text-black/60">Bring people, customers, work and money into one operating picture.</p><a className="mt-2 inline-block text-xs text-black/45 underline underline-offset-2" href="https://www.pexels.com/photo/professional-interview-in-modern-lagos-office-30688591/" target="_blank" rel="noreferrer">Photo by Ninthgrid on Pexels</a></figcaption></figure>
            <figure className="overflow-hidden rounded-2xl border border-black/10 bg-white shadow-sm"><img src="https://images.pexels.com/photos/30677714/pexels-photo-30677714.jpeg?auto=compress&cs=tinysrgb&w=1000" alt="A diverse business team collaborating in an office in Lagos" loading="lazy" decoding="async" width="1000" height="667" className="h-56 w-full object-cover" /><figcaption className="p-4"><p className="font-semibold text-[var(--av-text)]">Work as one team</p><p className="mt-1 text-sm leading-6 text-black/60">Keep ownership, decisions and next steps visible across teams.</p><a className="mt-2 inline-block text-xs text-black/45 underline underline-offset-2" href="https://www.pexels.com/photo/diverse-team-in-business-meeting-at-lagos-office-30677714/" target="_blank" rel="noreferrer">Photo by Ninthgrid on Pexels</a></figcaption></figure>
            <figure className="overflow-hidden rounded-2xl border border-black/10 bg-white shadow-sm"><img src="https://images.pexels.com/photos/3869649/pexels-photo-3869649.jpeg?auto=compress&cs=tinysrgb&w=1000" alt="African women working together in an office meeting" loading="lazy" decoding="async" width="1000" height="667" className="h-56 w-full object-cover" /><figcaption className="p-4"><p className="font-semibold text-[var(--av-text)]">Make better decisions</p><p className="mt-1 text-sm leading-6 text-black/60">Give people the context they need to move with confidence.</p><a className="mt-2 inline-block text-xs text-black/45 underline underline-offset-2" href="https://www.pexels.com/photo/office-team-having-a-meeting-3869649/" target="_blank" rel="noreferrer">Photo by PICHA Stock on Pexels</a></figcaption></figure>
          </div>
        </div>
      </section>

      <section className="av-home-section">
        <div className="mx-auto max-w-7xl px-4 sm:px-6">
          <div className="grid gap-12 lg:grid-cols-[.8fr_1.2fr] lg:items-end" data-home-reveal>
            <div>
              <p className="av-home-eyebrow">Built for action</p>
              <h2 className="av-home-section-title">Powerful underneath.<br />Simple on top.</h2>
            </div>
            <p className="av-home-section-copy">No technical language required. Avenize progressively reveals the detail you need, when you need it — without making you learn how the system is built.</p>
          </div>
          <div className="mt-12 grid gap-5 md:grid-cols-3" data-home-reveal>
            {[
              ['State of the business', 'One place to understand what is happening now.'],
              ['Context at the moment of action', 'The why, who, money and next step stay close to the work.'],
              ['A system that improves with you', 'The more your business runs through Avenize, the clearer its operating picture becomes.'],
            ].map(([title, copy], i) => <article key={title} className="border-t border-black/15 pt-5"><span className="text-xs font-bold text-[var(--av-text-muted)]">0{i + 1}</span><h3 className="mt-8 text-2xl font-semibold tracking-tight">{title}</h3><p className="mt-3 max-w-sm text-sm leading-relaxed text-[var(--av-text-muted)]">{copy}</p></article>)}
          </div>
        </div>
      </section>

      <section id="how-it-works" className="av-home-section av-home-section--soft" aria-labelledby="how-it-works-title">
        <div className="mx-auto max-w-7xl px-4 sm:px-6">
          <div data-home-reveal>
            <p className="av-home-eyebrow">A clearer way to get started</p>
            <h2 id="how-it-works-title" className="av-home-section-title">From scattered operations to a clearer business in three steps.</h2>
            <p className="av-home-section-copy">Start with the work you already do. Bring the right people and information together as your workspace takes shape.</p>
          </div>
          <ol className="mt-10 grid gap-5 md:grid-cols-3" data-home-reveal>
            {[
              ['Create your workspace', 'Set up your business space and add the basic details your team needs to work with shared context.'],
              ['Bring your team and work together', 'Invite colleagues, define responsibilities and organise customers, projects and day-to-day work.'],
              ['See what needs attention', 'Use connected information and role-relevant views to understand progress, decisions and next steps.'],
            ].map(([title, copy], index) => <li key={title} className="rounded-2xl border border-black/10 bg-white p-6">
              <span className="inline-flex h-10 w-10 items-center justify-center rounded-full bg-[var(--av-primary)] text-sm font-bold text-white">0{index + 1}</span>
              <h3 className="mt-6 text-xl font-semibold tracking-tight">{title}</h3>
              <p className="mt-3 text-sm leading-6 text-[var(--av-text-muted)]">{copy}</p>
            </li>)}
          </ol>
          <div className="mt-8" data-home-reveal><Link to="/signup" className="av-home-primary">Create your workspace <ArrowRight size={18} /></Link></div>
        </div>
      </section>

      <section className="av-home-section" aria-labelledby="faq-title">
        <div className="mx-auto grid max-w-7xl gap-10 px-4 sm:px-6 lg:grid-cols-[.7fr_1.3fr]">
          <div data-home-reveal>
            <p className="av-home-eyebrow">Good questions</p>
            <h2 id="faq-title" className="av-home-section-title">Before you bring your business in.</h2>
            <p className="av-home-section-copy">A few things worth knowing as you explore whether Avenize fits the way your business works.</p>
          </div>
          <div className="divide-y divide-black/10 border-y border-black/10" data-home-reveal>
            {[
              ['What is Avenize?', 'Avenize is a Business Operating System that connects the context around customers, people, money and work so teams can understand operations and act with greater clarity.'],
              ['Who is Avenize for?', 'Avenize is designed for founders and teams in growing businesses, including service businesses and SMEs that need better coordination across daily operations.'],
              ['Can a small business use Avenize?', 'Yes. You can begin with the parts of the business you need to organise now and expand your use as your team and operations grow.'],
              ['Do I need to replace every tool immediately?', 'No. Start by establishing your workspace and bringing relevant work into Avenize. Review integrations and migration options against the tools you currently rely on.'],
              ['Can I control what my team members see?', 'Avenize is designed around roles, permissions and workspace boundaries. Access should be assigned according to each person’s responsibilities.'],
              ['How is my business information handled?', 'Avenize is built with workspace separation and access controls in mind. Review the published Privacy Policy and Security information for the current details and commitments.'],
              ['Where can I see plans and pricing?', 'Visit the pricing page for current plan information, billing options and included capabilities.'],
              ['How do I get started?', 'Create an account, set up your business workspace and invite the people who need to work with you.'],
            ].map(([question, answer]) => <details key={question} className="group py-5">
              <summary className="flex cursor-pointer list-none items-center justify-between gap-4 text-base font-semibold marker:content-none">
                {question}
                <span className="flex h-7 w-7 shrink-0 items-center justify-center rounded-full border border-black/15 text-lg font-normal transition-transform group-open:rotate-45" aria-hidden="true">+</span>
              </summary>
              <p className="max-w-3xl pt-4 pr-10 text-sm leading-7 text-[var(--av-text-muted)]">{answer}</p>
            </details>)}
          </div>
        </div>
      </section>

      <section className="av-home-final">
        <div className="mx-auto max-w-7xl px-4 sm:px-6">
          <div className="av-home-final__panel" data-home-reveal>
            <p className="av-home-eyebrow">Put the business in one picture</p>
            <h2>See what matters. Understand what is connected. Move with confidence.</h2>
            <p>Avenize is the Business Operating System for doers who want better results — without needing to become system experts.</p>
            <Link to="/signup" className="av-home-primary">Start with Avenize <ArrowRight size={18} /></Link>
          </div>
        </div>
      </section>
      <MarketingFooter />
    </main>
  )
}
