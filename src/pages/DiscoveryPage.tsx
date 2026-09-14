import { Link, useParams } from 'react-router-dom'

const competitors: Record<string, { name: string; category: string; summary: string }> = {
  zoho: {
    name: 'Zoho',
    category: 'business software suite',
    summary: 'Compare Avenize with Zoho when your priority is connecting CRM, operations, finance, people and business intelligence in one operating model.',
  },
  hubspot: {
    name: 'HubSpot',
    category: 'CRM and customer platform',
    summary: 'Compare Avenize with HubSpot when you are evaluating whether customer management should sit inside a broader business operating system.',
  },
  odoo: {
    name: 'Odoo',
    category: 'business management suite',
    summary: 'Compare Avenize with Odoo when you are evaluating an integrated business platform across customer, operational and financial workflows.',
  },
  monday: {
    name: 'Monday.com',
    category: 'work management platform',
    summary: 'Compare Avenize with Monday.com when your team wants work management connected to CRM, revenue, finance and organizational workflows.',
  },
  clickup: {
    name: 'ClickUp',
    category: 'work management platform',
    summary: 'Compare Avenize with ClickUp when you are deciding whether project and task management should be part of a wider business operating system.',
  },
  asana: {
    name: 'Asana',
    category: 'work management platform',
    summary: 'Compare Avenize with Asana when operational work needs to connect with customer, revenue, finance and people workflows.',
  },
  salesforce: {
    name: 'Salesforce',
    category: 'CRM platform',
    summary: 'Compare Avenize with Salesforce when you are evaluating CRM alongside broader business operations and intelligence.',
  },
}

const comparisonAreas = [
  ['Business model', 'Avenize is positioned as a multi-tenant business operating system rather than an accounting-only, CRM-only or project-only product.'],
  ['Connected data', 'Avenize is designed around one connected business data model so modules can share context instead of operating as isolated tools.'],
  ['Business intelligence', 'The Business Brain is designed to classify business state, diagnose metric changes, recommend next actions and track outcomes.'],
  ['Organization structure', 'Avenize supports parent companies, subsidiaries and per-subsidiary workspaces with consolidated visibility.'],
  ['Security', 'Avenize uses business-level row-level security, role-based access, MFA, audit trails and approval workflows.'],
]

function slugToName(slug: string) {
  return competitors[slug]?.name ?? slug.replace(/-/g, ' ').replace(/\b\w/g, (c) => c.toUpperCase())
}

export default function DiscoveryPage() {
  const { competitor } = useParams<{ competitor?: string }>()
  const isComparison = Boolean(competitor)
  const selected = competitor ? competitors[competitor] : undefined
  const competitorName = competitor ? slugToName(competitor) : undefined

  return (
    <main className="min-h-screen bg-white text-slate-950">
      <header className="border-b border-slate-200">
        <div className="mx-auto flex max-w-6xl items-center justify-between px-6 py-5">
          <Link to="/" className="text-xl font-bold tracking-tight">Avenize</Link>
          <nav className="flex items-center gap-5 text-sm">
            <Link to="/pricing" className="text-slate-600 hover:text-slate-950">Pricing</Link>
            <Link to="/signup" className="rounded-lg bg-slate-950 px-4 py-2 font-semibold text-white hover:bg-slate-800">Get started</Link>
          </nav>
        </div>
      </header>

      <section className="mx-auto max-w-5xl px-6 pb-16 pt-20">
        <p className="mb-4 text-sm font-semibold uppercase tracking-[0.18em] text-slate-500">Avenize alternatives & comparisons</p>
        <h1 className="max-w-4xl text-4xl font-bold tracking-tight sm:text-6xl">
          {isComparison ? `Avenize vs ${competitorName}` : 'Looking for an alternative to disconnected business software?'}
        </h1>
        <p className="mt-6 max-w-3xl text-lg leading-8 text-slate-600">
          {selected?.summary ?? 'Avenize brings CRM, sales, finance, people, operations, meetings and business intelligence into one connected business operating system. Use this page to evaluate whether that model fits your organization.'}
        </p>
        <div className="mt-8 flex flex-wrap gap-3">
          <Link to="/signup" className="rounded-lg bg-slate-950 px-5 py-3 font-semibold text-white">Create an Avenize account</Link>
          <Link to="/pricing" className="rounded-lg border border-slate-300 px-5 py-3 font-semibold text-slate-900">View pricing</Link>
        </div>
      </section>

      {selected && (
        <section className="mx-auto max-w-5xl px-6 pb-14">
          <div className="rounded-2xl border border-slate-200 bg-slate-50 p-6 sm:p-8">
            <p className="text-sm font-semibold text-slate-500">Evaluation context</p>
            <h2 className="mt-2 text-2xl font-bold">Avenize and {selected.name} solve overlapping business problems in different ways.</h2>
            <p className="mt-3 max-w-3xl leading-7 text-slate-600">
              {selected.name} is a {selected.category}. Avenize is a broader business operating system. The right choice depends on the workflows, integrations, organizational structure and level of consolidation your business needs.
            </p>
            <p className="mt-4 text-sm text-slate-500">This is an informational comparison. Verify current features, pricing and integrations with each provider before purchasing.</p>
          </div>
        </section>
      )}

      <section className="mx-auto max-w-5xl px-6 pb-16">
        <h2 className="text-3xl font-bold">What to evaluate</h2>
        <div className="mt-6 grid gap-4 sm:grid-cols-2">
          {comparisonAreas.map(([title, body]) => (
            <article key={title} className="rounded-2xl border border-slate-200 p-6">
              <h3 className="font-semibold">{title}</h3>
              <p className="mt-2 text-sm leading-6 text-slate-600">{body}</p>
            </article>
          ))}
        </div>
      </section>

      <section className="border-y border-slate-200 bg-slate-50">
        <div className="mx-auto max-w-5xl px-6 py-16">
          <h2 className="text-3xl font-bold">More alternatives to explore</h2>
          <div className="mt-6 flex flex-wrap gap-3">
            {Object.entries(competitors).map(([slug, item]) => (
              <Link key={slug} to={`/alternatives/${slug}`} className="rounded-full border border-slate-300 bg-white px-4 py-2 text-sm font-medium hover:border-slate-500">
                Avenize vs {item.name}
              </Link>
            ))}
          </div>
        </div>
      </section>

      <footer className="mx-auto max-w-5xl px-6 py-10 text-sm text-slate-500">
        <p>Avenize is an AI-powered business operating system for connected business operations.</p>
      </footer>
    </main>
  )
}
