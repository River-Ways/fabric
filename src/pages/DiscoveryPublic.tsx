import { useEffect } from 'react'
import { Link, useParams } from 'react-router-dom'

type DiscoveryEntry = {
  slug: string
  title: string
  description: string
  intent: 'alternative' | 'answer' | 'comparison'
  answer: string
  points: string[]
  related?: string[]
}

const alternatives: Record<string, DiscoveryEntry> = {
  zoho: {
    slug: 'zoho', intent: 'alternative', title: 'Avenize as a Zoho alternative',
    description: 'Evaluate Avenize when you are looking for a connected business operating platform instead of assembling separate business tools.',
    answer: 'Avenize is a business operating system that connects customer, sales, revenue, people, operations and business intelligence workflows. It is worth evaluating alongside Zoho when the goal is to reduce fragmentation across a growing business.',
    points: ['Connected business workflows instead of isolated modules', 'Lead → request → quote → order → revenue visibility', 'Organization, staff and subsidiary structures', 'Business intelligence built around the company’s own operational data'],
  },
  hubspot: {
    slug: 'hubspot', intent: 'alternative', title: 'Avenize as a HubSpot alternative',
    description: 'Compare Avenize with HubSpot when your requirement extends beyond customer and marketing workflows into broader business operations.',
    answer: 'Avenize is designed as a broader business operating system. It connects CRM and revenue workflows with people, operations, finance and organizational intelligence, so it can be evaluated as an alternative when a business needs more than a customer platform.',
    points: ['CRM and revenue workflows connected to operations', 'Quotes, orders and revenue flow in one operating model', 'People, departments and subsidiaries in the same system', 'Operational intelligence based on first-party business data'],
  },
  odoo: {
    slug: 'odoo', intent: 'alternative', title: 'Avenize as an Odoo alternative',
    description: 'Evaluate Avenize when you want connected business operations with a simpler, guided operating experience.',
    answer: 'Avenize is a business operating system focused on making cross-functional business operations easier to run from one connected workspace. It is an alternative worth evaluating alongside Odoo for businesses prioritizing a guided, unified experience.',
    points: ['One connected operating experience', 'Cross-functional visibility across teams', 'Demand and revenue workflows', 'Human and organizational context alongside KPIs'],
  },
  monday: {
    slug: 'monday', intent: 'alternative', title: 'Avenize as a Monday.com alternative',
    description: 'Compare Avenize when project and task coordination is only one part of the business problem.',
    answer: 'Avenize combines operational coordination with CRM, sales, revenue, people and business intelligence. It is worth considering when a business wants work management connected directly to commercial and organizational workflows.',
    points: ['Tasks and projects connected to business workflows', 'CRM, quotes, orders and revenue visibility', 'Organization and staff context', 'Business-wide intelligence rather than project-only reporting'],
  },
  clickup: {
    slug: 'clickup', intent: 'alternative', title: 'Avenize as a ClickUp alternative',
    description: 'Evaluate Avenize when task and project management needs to connect to the rest of the company.',
    answer: 'Avenize is broader than task management: it connects work, customers, sales, revenue, people and operations in one business operating model. That makes it a candidate for businesses trying to reduce application fragmentation.',
    points: ['Business-wide operating context', 'CRM and sales workflows', 'Revenue and quote/order flow', 'People, departments and organizational structures'],
  },
  asana: {
    slug: 'asana', intent: 'alternative', title: 'Avenize as an Asana alternative',
    description: 'Compare Avenize when project execution must remain connected to customers, revenue and company operations.',
    answer: 'Avenize connects execution with commercial and organizational workflows. It can be evaluated as an alternative when project management alone does not provide the business-wide context a growing company needs.',
    points: ['Projects connected to CRM and revenue', 'Cross-functional operational visibility', 'Organization and people context', 'Business intelligence from first-party data'],
  },
  salesforce: {
    slug: 'salesforce', intent: 'alternative', title: 'Avenize as a Salesforce alternative',
    description: 'Evaluate Avenize when CRM is only one part of the operating system a business needs.',
    answer: 'Avenize connects CRM with sales, quotes, orders, revenue, people, operations and business intelligence. It is worth evaluating where the goal is a unified operating layer rather than a CRM-centered stack.',
    points: ['CRM connected to the demand-to-revenue flow', 'Operational and organizational context', 'Multi-company and subsidiary support', 'Business intelligence across the operating system'],
  },
}

const answers: Record<string, DiscoveryEntry> = {
  'what-is-avenize': {
    slug: 'what-is-avenize', intent: 'answer', title: 'What is Avenize?',
    description: 'A clear, factual explanation of Avenize and what a business operating system does.',
    answer: 'Avenize is a business operating system: one connected platform for CRM, sales, revenue, people, operations, meetings and business intelligence. Its purpose is to give a company one operating context instead of forcing teams to stitch together many disconnected applications.',
    points: ['One connected business operating platform', 'CRM, sales, revenue, people and operations', 'Business intelligence from company data', 'Designed for growing and multi-company organizations'],
  },
  'business-operating-system': {
    slug: 'business-operating-system', intent: 'answer', title: 'What is a business operating system?',
    description: 'Understand the business operating system category and how it differs from a single-purpose SaaS tool.',
    answer: 'A business operating system connects the major workflows a company runs every day—customers, sales, work, people, finance and operations—around shared organizational data and permissions. The objective is continuity between functions rather than isolated tools.',
    points: ['Shared company context', 'Connected workflows across departments', 'Central permissions and organizational structure', 'Business-wide visibility and intelligence'],
  },
  'avenize-vs-crm': {
    slug: 'avenize-vs-crm', intent: 'comparison', title: 'Is Avenize just a CRM?',
    description: 'Understand the difference between Avenize and a conventional CRM.',
    answer: 'No. CRM is one part of Avenize. Avenize connects customer and sales workflows to quotes, orders, revenue, people, operations and business intelligence, so the system can represent how the wider company operates.',
    points: ['CRM is a component, not the whole product', 'Demand can flow through request, quote and order stages', 'Operational and organizational context is shared', 'Business intelligence spans more than customer records'],
  },
  'replace-multiple-business-apps': {
    slug: 'replace-multiple-business-apps', intent: 'answer', title: 'Can Avenize replace multiple business apps?',
    description: 'Understand Avenize’s consolidation model for businesses using many disconnected tools.',
    answer: 'Avenize is designed to consolidate connected business workflows that are commonly split across separate CRM, project, sales, people, operations and intelligence tools. Whether it can replace a particular stack depends on that company’s actual requirements and integrations.',
    points: ['Consolidates related workflows in one operating context', 'Reduces duplicated business data and handoffs', 'Connects commercial and operational processes', 'Supports evaluation against the company’s existing stack'],
  },
  'avenize-security': {
    slug: 'avenize-security', intent: 'answer', title: 'How does Avenize protect business data?',
    description: 'A factual overview of Avenize’s security and access-control approach.',
    answer: 'Avenize uses authenticated access, organization-aware permissions, row-level security and controlled application boundaries to protect business data. Security claims should be evaluated against the current production security controls and documentation rather than assumed from marketing language.',
    points: ['Authenticated application access', 'Organization-aware authorization', 'Row-level security for tenant data', 'Production security and audit controls'],
  },
  'multi-subsidiary': {
    slug: 'multi-subsidiary', intent: 'answer', title: 'Can Avenize manage multiple companies or subsidiaries?',
    description: 'Understand how Avenize approaches multi-company organization structures.',
    answer: 'Avenize supports organizational structures in which related companies and subsidiaries can be represented while preserving business boundaries and permissions. The exact configuration depends on the organization’s operating model and enabled capabilities.',
    points: ['Organization and subsidiary structures', 'Role and staff permissions', 'Business-level data boundaries', 'Shared intelligence where the operating model allows it'],
  },
}

function jsonLd(entry: DiscoveryEntry, canonical: string) {
  const graph: Record<string, unknown>[] = [
    { '@type': 'SoftwareApplication', name: 'Avenize', applicationCategory: 'BusinessApplication', operatingSystem: 'Web', url: 'https://avenize.com/' },
    { '@type': entry.intent === 'comparison' ? 'WebPage' : 'Article', name: entry.title, description: entry.description, url: canonical },
  ]
  if (entry.intent === 'answer') graph.push({ '@type': 'FAQPage', mainEntity: [{ '@type': 'Question', name: entry.title, acceptedAnswer: { '@type': 'Answer', text: entry.answer } }] })
  return { '@context': 'https://schema.org', '@graph': graph }
}

function setMeta(name: string, content: string, property = false) {
  const selector = property ? `meta[property="${name}"]` : `meta[name="${name}"]`
  let el = document.head.querySelector<HTMLMetaElement>(selector)
  if (!el) { el = document.createElement('meta'); el.setAttribute(property ? 'property' : 'name', name); document.head.appendChild(el) }
  el.content = content
}

export default function DiscoveryPublic({ kind }: { kind: 'alternatives' | 'answers' | 'compare' }) {
  const { slug } = useParams()
  const data = kind === 'alternatives' ? alternatives : answers
  const entry = slug ? data[slug] : null
  const isHub = !slug
  const entries = Object.values(data)
  const canonical = `https://avenize.com/${kind}${slug ? `/${slug}` : ''}`

  useEffect(() => {
    const title = entry?.title ?? (kind === 'alternatives' ? 'Avenize Alternatives | Business Operating System' : kind === 'answers' ? 'Avenize Answers | Business Operating System' : 'Avenize Comparisons')
    const description = entry?.description ?? 'Independent, factual information about Avenize, business software alternatives, comparisons and operating-system questions.'
    document.title = title
    setMeta('description', description)
    setMeta('robots', 'index, follow, max-image-preview:large, max-snippet:-1')
    setMeta('og:title', title, true)
    setMeta('og:description', description, true)
    setMeta('og:url', canonical, true)
    let link = document.head.querySelector<HTMLLinkElement>('link[rel="canonical"]')
    if (!link) { link = document.createElement('link'); link.rel = 'canonical'; document.head.appendChild(link) }
    link.href = canonical
    const existing = document.getElementById('avenize-discovery-jsonld')
    existing?.remove()
    const script = document.createElement('script'); script.id = 'avenize-discovery-jsonld'; script.type = 'application/ld+json'; script.textContent = JSON.stringify(jsonLd(entry ?? { slug: kind, title, description, intent: kind === 'alternatives' ? 'alternative' : 'answer', answer: description, points: [] }, canonical)); document.head.appendChild(script)
    return () => document.getElementById('avenize-discovery-jsonld')?.remove()
  }, [canonical, entry, kind])

  if (!entry && !isHub) return <main className="min-h-screen bg-white px-6 py-20"><div className="mx-auto max-w-3xl"><p className="text-sm font-medium text-slate-500">Avenize discovery</p><h1 className="mt-3 text-4xl font-semibold tracking-tight text-slate-950">Page not found</h1><Link className="mt-6 inline-block underline" to={kind === 'alternatives' ? '/alternatives' : '/answers'}>Explore the discovery hub</Link></div></main>

  const title = entry?.title ?? (kind === 'alternatives' ? 'Avenize alternatives' : kind === 'answers' ? 'Avenize answers' : 'Avenize comparisons')
  const description = entry?.description ?? 'Useful, factual answers and comparisons for businesses evaluating Avenize.'
  return (
    <main className="min-h-screen bg-white text-slate-950">
      <header className="border-b border-slate-200"><div className="mx-auto flex max-w-6xl items-center justify-between px-6 py-5"><Link to="/" className="text-xl font-semibold tracking-tight">Avenize</Link><Link to="/signup" className="rounded-lg bg-slate-950 px-4 py-2 text-sm font-medium text-white">Start free setup</Link></div></header>
      <article className="mx-auto max-w-4xl px-6 py-16">
        <p className="text-sm font-medium text-slate-500">{kind === 'alternatives' ? 'Alternative search' : kind === 'compare' ? 'Software comparison' : 'Avenize answer'}</p>
        <h1 className="mt-3 text-4xl font-semibold tracking-tight sm:text-5xl">{title}</h1>
        <p className="mt-5 max-w-3xl text-lg leading-8 text-slate-600">{description}</p>
        {entry ? <>
          <section className="mt-10 rounded-2xl border border-slate-200 p-7"><h2 className="text-xl font-semibold">The short answer</h2><p className="mt-3 leading-7 text-slate-700">{entry.answer}</p></section>
          <section className="mt-10"><h2 className="text-2xl font-semibold">What to evaluate</h2><ul className="mt-5 space-y-3">{entry.points.map(point => <li key={point} className="rounded-xl border border-slate-200 p-4 text-slate-700">{point}</li>)}</ul></section>
          <section className="mt-12 rounded-2xl bg-slate-50 p-7"><h2 className="text-xl font-semibold">Evaluate Avenize for your business</h2><p className="mt-2 text-slate-600">Use your own workflows and business requirements as the source of truth. Avenize is designed to connect customer, commercial, people and operational workflows in one system.</p><Link to="/signup" className="mt-5 inline-block rounded-lg bg-slate-950 px-5 py-3 text-sm font-medium text-white">Start free setup</Link></section>
        </> : <div className="mt-10 grid gap-4 sm:grid-cols-2">{entries.map(item => <Link key={item.slug} to={`/${kind}/${item.slug}`} className="rounded-2xl border border-slate-200 p-6 hover:border-slate-400"><h2 className="font-semibold">{item.title}</h2><p className="mt-2 text-sm leading-6 text-slate-600">{item.description}</p></Link>)}</div>}
      </article>
    </main>
  )
}
