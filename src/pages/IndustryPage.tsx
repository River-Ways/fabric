import { ArrowRight, CheckCircle2 } from 'lucide-react'
import MarketingFooter from '../components/MarketingFooter'
import { AvenizeMark } from '../components/AvenizeMark'
import { Link, useParams } from 'react-router-dom'
import { useEffect } from 'react'
import { captureAttribution } from '../lib/attribution'

type IndustryContent = {
  name: string
  title: string
  description: string
  problems: string[]
  outcomes: string[]
  workflows: string[]
  scenario: string
  measures: string[]
  checklist: string[]
  faq: string
  boundary: string
}

const INDUSTRIES: Record<string, IndustryContent> = {
  'professional-services': {
    name: 'Professional Services',
    title: 'Avenize for Professional Services',
    description: 'Explore how professional services firms can connect client relationships, project delivery, team responsibilities and financial context with Avenize.',
    problems: ['Client conversations and delivery work live in separate places', 'Project ownership and deadlines are difficult to see across teams', 'Commercial context is disconnected from delivery decisions'],
    outcomes: ['Keep client context close to the work being delivered', 'Make owners, next steps and blocked work easier to see', 'Give leadership a clearer view of active business activity'],
    workflows: ['Client enquiry, qualification and follow-up', 'Project setup, task assignment and milestone review', 'Expense or approval context related to client delivery', 'Account review and next-action planning'],
    scenario: 'A new client accepts a proposal. The team needs to record the relationship, agree the scope, assign delivery ownership, track milestones and understand any related costs. Map that journey and check where each record is created, who updates it and how the owner sees progress.',
    measures: ['Enquiries awaiting a response', 'Active client work by owner and status', 'Milestones at risk or waiting for a decision', 'Work that needs a commercial or approval follow-up'],
    checklist: ['Define the client and project records the firm needs', 'Agree who owns client updates and delivery status', 'Map approval and financial handoffs', 'Test permissions for confidential client information'],
    faq: 'Can Avenize replace specialist professional-services or billing software?',
    boundary: 'Firms with specialist time recording, resource scheduling, legal practice management or regulated client-data requirements should validate those workflows separately and retain specialist tools where needed.'
  },
  'construction': {
    name: 'Construction & Contracting',
    title: 'Avenize for Construction Businesses',
    description: 'See how construction and contracting businesses can connect project ownership, procurement activity, people, approvals and financial context.',
    problems: ['Project delivery, procurement and cash commitments move on different timelines', 'Approval and responsibility gaps delay decisions', 'Leadership sees delivery risk only after updates are chased'],
    outcomes: ['Keep project and operational context easier to follow', 'Make ownership and approval steps visible', 'Give managers a clearer view of work waiting on action'],
    workflows: ['Project initiation, scope and responsibility assignment', 'Purchase request and approval tracking', 'Site or team task coordination', 'Cost, invoice and delivery-status review'],
    scenario: 'A project needs materials before a milestone can proceed. The team must identify the project, request the purchase, obtain the right approval, track the delivery and understand the cost context. Use this scenario to test records, responsibilities and handoffs without assuming that a full construction ERP or site-management suite is included.',
    measures: ['Projects with milestones approaching', 'Purchases waiting for review or delivery', 'Tasks blocked by people, materials or approvals', 'Financial items requiring project-level follow-up'],
    checklist: ['Map project, supplier and purchasing records', 'Define who can request and approve spend', 'Agree how site teams report progress and exceptions', 'Test document access and change history'],
    faq: 'Does Avenize replace construction estimating, scheduling or site-control systems?',
    boundary: 'Construction businesses may require specialist estimating, drawing control, safety, subcontractor, equipment or site-management systems. Verify those requirements and any statutory controls before considering consolidation.'
  },
  'retail': {
    name: 'Retail & Distribution',
    title: 'Avenize for Retail Businesses',
    description: 'Explore how retail and distribution teams can connect customer activity, stock decisions, purchasing, finance and operational follow-through.',
    problems: ['Customer demand and stock decisions are disconnected', 'Sales activity is difficult to relate to cash and purchasing', 'Different teams work from inconsistent product and operational records'],
    outcomes: ['Relate customer activity to stock and purchasing context', 'Make operational ownership and follow-up more visible', 'Help managers understand where work is waiting'],
    workflows: ['Customer enquiry, order follow-up and service', 'Stock receipt, adjustment and purchasing review', 'Supplier or expense approval', 'Sales, stock and operational exception review'],
    scenario: 'A fast-moving item is running low while customer demand continues. Trace how the team identifies the stock position, decides whether to reorder, approves the purchase, records receipt and follows up any customer commitments. Verify the exact inventory and purchasing capabilities available in the selected plan.',
    measures: ['Stock items requiring review', 'Purchases awaiting approval or receipt', 'Customer follow-ups linked to stock availability', 'Operational exceptions needing an owner'],
    checklist: ['Define item codes, units and location requirements', 'Confirm how stock movements and adjustments are recorded', 'Map purchasing approvals and supplier ownership', 'Test how inventory relates to sales and finance records'],
    faq: 'Can Avenize handle every warehouse, point-of-sale or distribution requirement?',
    boundary: 'Retailers with advanced POS, barcode scanning, warehouse automation, demand forecasting, ecommerce synchronization or regulated traceability needs should test those systems directly and retain specialist capabilities where necessary.'
  },
  'education': {
    name: 'Education & Training',
    title: 'Avenize for Education Businesses',
    description: 'See how education and training organizations can connect enquiries, programme operations, staff responsibilities, finance and follow-up.',
    problems: ['Learner enquiries and programme administration are spread across tools', 'Follow-up and enrolment responsibilities are difficult to track', 'Administrative work competes with programme delivery'],
    outcomes: ['Keep enquiry and customer context connected to operational work', 'Make ownership and follow-up easier to review', 'Give leadership a clearer picture of recurring activities'],
    workflows: ['Enquiry capture and prospective learner follow-up', 'Programme or service delivery coordination', 'Staff task and approval tracking', 'Fee, invoice and operational follow-up'],
    scenario: 'A prospective learner asks about a programme. The organization needs to record the enquiry, assign a response owner, track the next step, coordinate delivery preparation and follow up any financial record. Use this journey to test handoffs and information access without assuming that a full student information system is provided.',
    measures: ['Enquiries awaiting follow-up', 'Programme tasks and milestones by owner', 'Approvals or operational requests waiting for action', 'Financial follow-ups requiring review'],
    checklist: ['Map learner, parent or customer records and consent needs', 'Define who can access sensitive learner information', 'Agree how programmes and delivery tasks are represented', 'Validate fee, invoicing and reporting requirements'],
    faq: 'Does Avenize replace a learning management system or student information system?',
    boundary: 'Schools and training providers may need specialist admissions, student information, learning management, assessment, safeguarding or regulatory systems. Validate those requirements before considering a replacement.'
  }
}

export default function IndustryPage() {
  useEffect(() => { captureAttribution() }, [])
  const { slug = '' } = useParams()
  const d = INDUSTRIES[slug] || INDUSTRIES['professional-services']

  useEffect(() => {
    document.title = d.title
    setMeta('description', d.description)
    setCanonical(window.location.origin + window.location.pathname)
  }, [d.title, d.description])

  return (
    <div className="min-h-screen bg-[var(--av-color-parchment)] text-[var(--av-color-obsidian)]">
      <header className="border-b border-[var(--av-border)]">
        <div className="max-w-6xl mx-auto px-4 sm:px-6 py-5 flex justify-between">
          <Link to="/" className="inline-flex items-center gap-2 font-semibold text-lg tracking-tight">
            <AvenizeMark size={28} aria-label="Avenize" /><span>Avenize</span>
          </Link>
          <nav className="flex items-center gap-5 text-sm" aria-label="Main navigation">
            <Link to="/features/crm">Features</Link>
            <Link to="/pricing">Pricing</Link>
            <Link to="/resources">Resources</Link>
            <Link to="/contact" className="font-semibold text-[var(--av-color-forest)]">Contact</Link>
          </nav>
        </div>
      </header>

      <main>
        <section className="max-w-5xl mx-auto px-4 sm:px-6 py-20">
          <p className="text-sm font-semibold uppercase tracking-[.14em] text-[var(--av-color-forest)]">Avenize for {d.name}</p>
          <h1 className="mt-3 text-4xl sm:text-6xl font-semibold tracking-tight">Run the business without losing the connections between the work.</h1>
          <p className="mt-6 text-lg leading-8 text-[var(--av-color-slate)] max-w-3xl">{d.description} The right setup depends on the organization's processes, data and operating requirements.</p>
          <div className="mt-9 flex flex-wrap gap-3">
            <Link to="/pricing" className="inline-flex items-center gap-2 rounded-xl px-6 py-4 bg-[var(--av-color-forest)] text-[var(--av-color-parchment)] font-semibold">Review plans <ArrowRight size={17} /></Link>
            <Link to="/contact" className="inline-flex items-center gap-2 rounded-xl px-6 py-4 border border-[var(--av-border)] font-semibold">Explore contact options</Link>
          </div>
        </section>

        <section className="bg-[var(--av-color-parchment)] border-y border-[var(--av-border)]">
          <div className="max-w-6xl mx-auto px-4 sm:px-6 py-16 grid md:grid-cols-2 gap-6">
            <div className="av-card p-7">
              <p className="text-xs font-semibold uppercase tracking-widest text-[var(--av-color-slate)]">01 · Operating challenges</p>
              <h2 className="text-2xl font-semibold mt-3">Where work becomes disconnected</h2>
              <ul className="mt-5 space-y-3">{d.problems.map(x => <li key={x} className="flex gap-3 text-sm leading-6"><span className="mt-1 w-2 h-2 rounded-full bg-[var(--av-color-forest)] shrink-0" />{x}</li>)}</ul>
            </div>
            <div className="av-card p-7">
              <p className="text-xs font-semibold uppercase tracking-widest text-[var(--av-color-slate)]">02 · Intended outcomes</p>
              <h2 className="text-2xl font-semibold mt-3">What a connected view can help clarify</h2>
              <ul className="mt-5 space-y-3">{d.outcomes.map(x => <li key={x} className="flex gap-3 text-sm leading-6"><CheckCircle2 size={17} className="mt-0.5 text-[var(--av-color-electric-emerald)] shrink-0" />{x}</li>)}</ul>
            </div>
          </div>
        </section>

        <section className="max-w-6xl mx-auto px-4 sm:px-6 py-16">
          <p className="text-xs font-semibold uppercase tracking-widest text-[var(--av-color-slate)]">03 · Business workflows</p>
          <h2 className="text-3xl font-semibold mt-3">Processes to evaluate in your organization</h2>
          <div className="grid sm:grid-cols-2 gap-4 mt-7">{d.workflows.map((x, i) => <article key={x} className="av-card p-6"><p className="text-xs font-semibold text-[var(--av-color-slate)]">WORKFLOW {i + 1}</p><h3 className="font-semibold mt-2">{x}</h3><p className="text-sm leading-6 text-[var(--av-color-slate)] mt-2">Map the people, records, decisions and next action involved before choosing a system.</p></article>)}</div>
        </section>

        <section className="bg-[var(--av-color-parchment)]">
          <div className="max-w-5xl mx-auto px-4 sm:px-6 py-16">
            <p className="text-xs font-semibold uppercase tracking-widest text-[var(--av-color-slate)]">04 · Example workflow</p>
            <h2 className="text-3xl font-semibold mt-3">Follow one real business scenario</h2>
            <p className="text-base leading-8 text-[var(--av-color-slate)] mt-5">{d.scenario}</p>
          </div>
        </section>

        <section className="max-w-6xl mx-auto px-4 sm:px-6 py-16 grid md:grid-cols-2 gap-8">
          <div>
            <p className="text-xs font-semibold uppercase tracking-widest text-[var(--av-color-slate)]">05 · Management visibility</p>
            <h2 className="text-3xl font-semibold mt-3">Questions leaders should be able to answer</h2>
            <ul className="mt-5 space-y-3">{d.measures.map(x => <li key={x} className="flex gap-3 text-sm leading-6"><CheckCircle2 size={17} className="mt-0.5 text-[var(--av-color-electric-emerald)] shrink-0" />{x}</li>)}</ul>
          </div>
          <div className="av-card p-7">
            <p className="text-xs font-semibold uppercase tracking-widest text-[var(--av-color-slate)]">06 · Implementation checklist</p>
            <h2 className="text-2xl font-semibold mt-3">Prepare before rollout</h2>
            <ul className="mt-5 space-y-3">{d.checklist.map(x => <li key={x} className="text-sm leading-6">• {x}</li>)}</ul>
          </div>
        </section>

        <section className="bg-[var(--av-color-parchment)] border-y border-[var(--av-border)]">
          <div className="max-w-5xl mx-auto px-4 sm:px-6 py-16">
            <p className="text-xs font-semibold uppercase tracking-widest text-[var(--av-color-slate)]">07 · Fit and boundaries</p>
            <h2 className="text-3xl font-semibold mt-3">Know what must be validated</h2>
            <p className="text-base leading-8 text-[var(--av-color-slate)] mt-5">{d.boundary}</p>
            <div className="mt-8 border-t border-[var(--av-border)] pt-7">
              <h3 className="font-semibold">Frequently asked question</h3>
              <p className="font-medium mt-3">{d.faq}</p>
              <p className="text-sm leading-7 text-[var(--av-color-slate)] mt-2">The answer depends on the current product scope, plan entitlements and the specialist requirements of your organization. Test the exact workflow and retain any system that remains necessary.</p>
            </div>
          </div>
        </section>

        <section className="max-w-5xl mx-auto px-4 sm:px-6 py-16 text-center">
          <p className="text-xs font-semibold uppercase tracking-widest text-[var(--av-color-slate)]">Next step</p>
          <h2 className="text-3xl font-semibold mt-3">See whether the operating model fits your work</h2>
          <p className="text-base leading-7 text-[var(--av-color-slate)] mt-4">Compare the published plans, review the relevant feature workflows and test the process with the people who will use it.</p>
          <div className="mt-7 flex justify-center flex-wrap gap-3">
            <Link to="/pricing" className="rounded-xl px-6 py-3 bg-[var(--av-color-forest)] text-[var(--av-color-parchment)] font-semibold">View pricing</Link>
            <Link to="/features/crm" className="rounded-xl px-6 py-3 border border-[var(--av-border)] font-semibold">Explore features</Link>
          </div>
        </section>
      </main>
      <MarketingFooter />
    </div>
  )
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
