import { useEffect, useMemo, useState } from 'react'
import MarketingFooter from '../components/MarketingFooter'
import { AvenizeMark } from '../components/AvenizeMark'
import { Link } from 'react-router-dom'
import { ArrowRight, Calculator, CheckCircle2, Gauge, LineChart, LockKeyhole, Sparkles } from 'lucide-react'
import { captureAttribution } from '../lib/attribution'
import { formatNumber } from '../lib/format'

type ToolId = 'margin' | 'breakEven' | 'roi' | 'runway' | 'conversion' | 'clv' | 'health'

const tools: { id: ToolId; title: string; description: string }[] = [
  { id: 'margin', title: 'Profit margin', description: 'See the percentage of revenue left after costs.' },
  { id: 'breakEven', title: 'Break-even point', description: 'Estimate the revenue or units needed to cover fixed costs.' },
  { id: 'roi', title: 'ROI', description: 'Compare an investment with the value it produced.' },
  { id: 'runway', title: 'Cash runway', description: 'Estimate how many months current cash can cover average burn.' },
  { id: 'conversion', title: 'Sales conversion', description: 'Turn leads and wins into a simple conversion rate.' },
  { id: 'clv', title: 'Customer lifetime value', description: 'Estimate revenue from an average customer relationship.' },
  { id: 'health', title: 'Business health check', description: 'A quick self-assessment across cash, sales, customers, people and execution.' },
]

const n = (value: string) => {
  const parsed = Number(value.replace(/,/g, ''))
  return Number.isFinite(parsed) ? parsed : 0
}

export default function GrowthTools() {
  const [active, setActive] = useState<ToolId>('health')
  useEffect(() => {
    captureAttribution()
    document.title = 'Free Business Tools & Calculators | Avenize'
    setMeta('description', 'Free business calculators and practical growth-planning prompts for profit margin, break-even, ROI, cash runway, sales conversion, customer lifetime value and business health.')
    setCanonical(window.location.origin + window.location.pathname)
  }, [])

  const selected = tools.find((tool) => tool.id === active) ?? tools[0]

  return (
    <div>
      <main className="min-h-screen bg-[var(--av-home-bg)] text-[var(--av-text)]">
      <header className="border-b border-[var(--av-border)] bg-white/80 backdrop-blur-xl">
        <div className="max-w-6xl mx-auto px-4 sm:px-6 py-5 flex items-center justify-between gap-4">
          <Link to="/" className="inline-flex items-center gap-2 font-semibold tracking-tight text-lg"><AvenizeMark size={28} aria-label="Avenize" /><span>Avenize</span></Link>
          <div className="flex items-center gap-2">
            <Link to="/pricing" className="hidden sm:inline-flex min-h-10 items-center px-3 text-sm text-[var(--av-text-secondary)]">Pricing</Link>
            <Link to="/signup" className="inline-flex min-h-10 items-center gap-2 rounded-xl px-4 text-sm font-semibold bg-[var(--av-primary)] text-white">
              Get started <ArrowRight size={15} />
            </Link>
          </div>
        </div>
      </header>

      <section className="max-w-6xl mx-auto px-4 sm:px-6 pt-14 pb-10">
        <div className="max-w-3xl">
          <p className="text-sm font-semibold uppercase tracking-[.14em] text-[var(--av-primary)]">Avenize Growth Tools</p>
          <h1 className="mt-3 text-4xl sm:text-5xl font-semibold tracking-tight">Understand the business before you change it.</h1>
          <p className="mt-5 text-lg leading-8 text-[var(--av-text-secondary)]">
            Practical calculators and a short business health check for owners and teams. Use the result as a starting point, then bring the real business into Avenize for connected records, work and decisions.
          </p>
        </div>
      </section>

      <section className="max-w-6xl mx-auto px-4 sm:px-6 pb-16">
        <div className="grid lg:grid-cols-[260px_1fr] gap-6">
          <aside className="av-card p-2 h-fit">
            {tools.map((tool) => (
              <button
                key={tool.id}
                onClick={() => setActive(tool.id)}
                className={`w-full text-left rounded-xl px-3 py-3 transition ${active === tool.id ? 'bg-[var(--av-primary-soft)]' : 'hover:bg-black/[.03]'}`}
              >
                <span className="block text-sm font-semibold">{tool.title}</span>
                <span className="block mt-1 text-xs leading-5 text-[var(--av-text-secondary)]">{tool.description}</span>
              </button>
            ))}
          </aside>

          <div className="av-card p-5 sm:p-8">
            <div className="flex items-start gap-3 mb-7">
              <div className="h-11 w-11 rounded-xl grid place-items-center bg-[var(--av-primary-soft)] text-[var(--av-primary)]"><Calculator size={21} /></div>
              <div>
                <h2 className="text-2xl font-semibold">{selected.title}</h2>
                <p className="text-sm mt-1 text-[var(--av-text-secondary)]">{selected.description}</p>
              </div>
            </div>
            <ToolBody id={active} />
          </div>
        </div>
      </section>

      <section className="max-w-6xl mx-auto px-4 sm:px-6 py-14">
        <div className="max-w-3xl">
          <p className="text-sm font-semibold uppercase tracking-[.14em] text-[var(--av-primary)]">Make a plan</p>
          <h2 className="text-2xl sm:text-3xl font-semibold tracking-tight mt-3">Turn one calculation into a focused growth experiment.</h2>
          <p className="mt-3 leading-7 text-[var(--av-text-secondary)]">A number is useful when it changes a decision. Choose one constraint, decide what you will test and set a date to review the result. Keep the experiment small enough that your team can learn without losing sight of daily operations.</p>
          <div className="grid md:grid-cols-3 gap-4 mt-6">
            <article className="av-card p-5"><h3 className="font-semibold">1. Name the constraint</h3><p className="text-sm leading-6 mt-2 text-[var(--av-text-secondary)]">Is the pressure coming from cash, margin, conversion, repeat customers or delivery capacity?</p></article>
            <article className="av-card p-5"><h3 className="font-semibold">2. Choose one measure</h3><p className="text-sm leading-6 mt-2 text-[var(--av-text-secondary)]">Record the current baseline and define the one change that would count as progress.</p></article>
            <article className="av-card p-5"><h3 className="font-semibold">3. Review the result</h3><p className="text-sm leading-6 mt-2 text-[var(--av-text-secondary)]">Set an owner and review date. Keep the assumptions visible so the team can learn from the outcome.</p></article>
          </div>
        </div>
      </section>

      <section className="max-w-6xl mx-auto px-4 sm:px-6 py-14 border-t border-[var(--av-border)]">
        <div className="max-w-3xl">
          <p className="text-sm font-semibold uppercase tracking-[.14em] text-[var(--av-primary)]">Market questions</p>
          <h2 className="text-2xl sm:text-3xl font-semibold tracking-tight mt-3">Ask the market before you scale spend.</h2>
          <div className="grid md:grid-cols-3 gap-4 mt-6">
            <article className="av-card p-5"><h3 className="font-semibold">Customer</h3><p className="text-sm leading-6 mt-2 text-[var(--av-text-secondary)]">Who has the problem, how often does it occur and what do they do today?</p></article>
            <article className="av-card p-5"><h3 className="font-semibold">Offer</h3><p className="text-sm leading-6 mt-2 text-[var(--av-text-secondary)]">What outcome are you promising, what does it cost to deliver and what evidence supports the price?</p></article>
            <article className="av-card p-5"><h3 className="font-semibold">Channel</h3><p className="text-sm leading-6 mt-2 text-[var(--av-text-secondary)]">Where can the right customer discover the offer, and how will you distinguish attention from qualified demand?</p></article>
          </div>
        </div>
      </section>

      <section className="max-w-6xl mx-auto px-4 sm:px-6 py-14 border-t border-[var(--av-border)]">
        <div className="max-w-3xl">
          <p className="text-sm font-semibold uppercase tracking-[.14em] text-[var(--av-primary)]">Assumptions and limits</p>
          <h2 className="text-2xl sm:text-3xl font-semibold tracking-tight mt-3">Understand what the calculator can—and cannot—tell you.</h2>
          <p className="mt-3 leading-7 text-[var(--av-text-secondary)]">Each result is a simple estimate based on the values and definitions you enter. The tools do not supply industry benchmarks, verify your source figures or forecast future performance. Use consistent periods and accounting definitions when comparing results.</p>
          <p className="mt-3 leading-7 text-[var(--av-text-secondary)]">The figures are used for the calculation in this page and are not saved as business records. Avoid entering confidential customer or employee information. For tax, investment, lending or other high-stakes decisions, verify the inputs and seek qualified professional guidance.</p>
        </div>
      </section>

      <section className="border-t border-[var(--av-border)] bg-white">
        <div className="max-w-6xl mx-auto px-4 sm:px-6 py-14 grid md:grid-cols-3 gap-5">
          {[
            [Gauge, 'See the state', 'Start with the numbers you already know.'],
            [LineChart, 'Connect the work', 'Avenize links customers, sales, money, people and projects.'],
            [LockKeyhole, 'Keep control', 'Your workspace remains private and access-controlled.'],
          ].map(([Icon, title, body]) => (
            <div key={String(title)} className="av-card p-6">
              <Icon size={20} className="text-[var(--av-primary)]" />
              <h3 className="font-semibold mt-4">{String(title)}</h3>
              <p className="text-sm leading-6 mt-2 text-[var(--av-text-secondary)]">{String(body)}</p>
            </div>
          ))}
        </div>
      </section>

      <section className="max-w-6xl mx-auto px-4 sm:px-6 py-16">
        <div className="rounded-3xl border border-[var(--av-border)] bg-[var(--av-surface)] p-7 sm:p-10 flex flex-col md:flex-row md:items-center justify-between gap-7">
          <div className="max-w-2xl">
            <div className="flex items-center gap-2 text-[var(--av-primary)] text-sm font-semibold"><Sparkles size={16} /> From a calculation to a connected business</div>
            <h2 className="text-2xl sm:text-3xl font-semibold tracking-tight mt-3">Keep the result. Then bring the real work together.</h2>
            <p className="mt-3 text-[var(--av-text-secondary)] leading-7">The tools above use only the numbers you enter. Avenize can connect the underlying business records so future decisions can be grounded in the actual state of the business.</p>
          </div>
          <Link to="/signup" className="shrink-0 inline-flex items-center justify-center gap-2 min-h-12 rounded-xl px-5 bg-[var(--av-primary)] text-white font-semibold">
            Get started <ArrowRight size={17} />
          </Link>
        </div>
      </section>
      </main>
      <MarketingFooter />
    </div>
  )
}

function Field({ label, value, onChange, suffix }: { label: string; value: string; onChange: (value: string) => void; suffix?: string }) {
  return (
    <label className="block">
      <span className="text-sm font-medium">{label}</span>
      <div className="mt-2 flex items-center rounded-xl border border-[var(--av-border)] bg-white overflow-hidden focus-within:ring-2 focus-within:ring-[var(--av-primary-soft)]">
        <input value={value} onChange={(e) => onChange(e.target.value)} inputMode="decimal" className="w-full px-4 py-3 outline-none bg-transparent" />
        {suffix && <span className="px-3 text-sm text-[var(--av-text-secondary)]">{suffix}</span>}
      </div>
    </label>
  )
}

function Result({ label, value, note }: { label: string; value: string; note: string }) {
  return (
    <div className="mt-6 rounded-2xl bg-[var(--av-primary-soft)] p-5">
      <p className="text-xs uppercase tracking-[.12em] text-[var(--av-text-secondary)]">{label}</p>
      <p className="text-3xl font-semibold mt-2">{value}</p>
      <p className="text-sm mt-2 text-[var(--av-text-secondary)]">{note}</p>
    </div>
  )
}

function ToolBody({ id }: { id: ToolId }) {
  const [values, setValues] = useState<Record<string, string>>({})
  const set = (key: string) => (value: string) => setValues((prev) => ({ ...prev, [key]: value }))
  const v = (key: string) => n(values[key] ?? '')

  if (id === 'margin') {
    const revenue = v('revenue'), profit = v('profit')
    const result = revenue > 0 ? (profit / revenue) * 100 : 0
    return <><div className="grid sm:grid-cols-2 gap-4"><Field label="Revenue" value={values.revenue ?? ''} onChange={set('revenue')} /><Field label="Profit" value={values.profit ?? ''} onChange={set('profit')} /></div><Result label="Profit margin" value={`${result.toFixed(1)}%`} note="Calculated as profit ÷ revenue. Use your accounting definition of profit consistently." /></>
  }

  if (id === 'breakEven') {
    const fixed = v('fixed'), price = v('price'), variable = v('variable')
    const contribution = price - variable
    const units = contribution > 0 ? fixed / contribution : 0
    return <><div className="grid sm:grid-cols-3 gap-4"><Field label="Fixed costs" value={values.fixed ?? ''} onChange={set('fixed')} /><Field label="Price per unit" value={values.price ?? ''} onChange={set('price')} /><Field label="Variable cost per unit" value={values.variable ?? ''} onChange={set('variable')} /></div><Result label="Break-even units" value={contribution > 0 ? units.toFixed(0) : '—'} note="Requires a positive contribution margin per unit." /></>
  }

  if (id === 'roi') {
    const gain = v('gain'), cost = v('cost')
    const result = cost > 0 ? ((gain - cost) / cost) * 100 : 0
    return <><div className="grid sm:grid-cols-2 gap-4"><Field label="Value returned" value={values.gain ?? ''} onChange={set('gain')} /><Field label="Investment cost" value={values.cost ?? ''} onChange={set('cost')} /></div><Result label="ROI" value={`${result.toFixed(1)}%`} note="ROI = (value returned − investment cost) ÷ investment cost." /></>
  }

  if (id === 'runway') {
    const cash = v('cash'), burn = v('burn')
    const months = burn > 0 ? cash / burn : 0
    return <><div className="grid sm:grid-cols-2 gap-4"><Field label="Cash available" value={values.cash ?? ''} onChange={set('cash')} /><Field label="Average monthly net burn" value={values.burn ?? ''} onChange={set('burn')} /></div><Result label="Estimated runway" value={burn > 0 ? `${months.toFixed(1)} months` : '—'} note="This is a simple cash ÷ monthly burn estimate, not a forecast." /></>
  }

  if (id === 'conversion') {
    const leads = v('leads'), wins = v('wins')
    const result = leads > 0 ? (wins / leads) * 100 : 0
    return <><div className="grid sm:grid-cols-2 gap-4"><Field label="Qualified leads" value={values.leads ?? ''} onChange={set('leads')} /><Field label="Won customers" value={values.wins ?? ''} onChange={set('wins')} /></div><Result label="Conversion rate" value={`${result.toFixed(1)}%`} note="Uses the period and definition you enter; keep both consistent when comparing periods." /></>
  }

  if (id === 'clv') {
    const value = v('value'), purchases = v('purchases'), years = v('years')
    const result = value * purchases * years
    return <><div className="grid sm:grid-cols-3 gap-4"><Field label="Average order value" value={values.value ?? ''} onChange={set('value')} /><Field label="Purchases per year" value={values.purchases ?? ''} onChange={set('purchases')} /><Field label="Average relationship years" value={values.years ?? ''} onChange={set('years')} /></div><Result label="Estimated customer value" value={formatNumber(result, { maximumFractionDigits: 0 })} note="A simple revenue-based estimate; it does not subtract service or acquisition costs." /></>
  }

  return <HealthCheck />
}

function HealthCheck() {
  const questions = [
    ['cash', 'I can see my current cash position.'],
    ['sales', 'I know what is happening in my sales pipeline.'],
    ['customers', 'I know which customers need attention.'],
    ['people', 'My team knows what they own and what is waiting.'],
    ['execution', 'I can see important work that is late or blocked.'],
  ] as const
  const [answers, setAnswers] = useState<Record<string, number>>({})
  const answered = questions.filter(([key]) => answers[key] !== undefined).length
  const score = answered ? Math.round((Object.values(answers).reduce((a, b) => a + b, 0) / (answered * 4)) * 100) : 0
  const band = score >= 75 ? 'Strong visibility' : score >= 50 ? 'Some visibility gaps' : 'Important visibility gaps'

  return (
    <div>
      <p className="text-sm text-[var(--av-text-secondary)] mb-6">Answer from your current experience. This assessment is a self-check, not a diagnosis from your business data.</p>
      <div className="space-y-4">
        {questions.map(([key, question]) => (
          <div key={key} className="rounded-2xl border border-[var(--av-border)] p-4">
            <p className="font-medium">{question}</p>
            <div className="flex flex-wrap gap-2 mt-3">
              {[1, 2, 3, 4].map((value) => (
                <button key={value} onClick={() => setAnswers((prev) => ({ ...prev, [key]: value }))} className={`min-w-11 min-h-10 rounded-lg border text-sm ${answers[key] === value ? 'bg-[var(--av-primary)] text-white border-transparent' : 'border-[var(--av-border)] hover:bg-black/[.03]'}`}>
                  {value}
                </button>
              ))}
            </div>
          </div>
        ))}
      </div>
      <div className="mt-6 rounded-2xl bg-[var(--av-primary-soft)] p-5">
        <p className="text-xs uppercase tracking-[.12em] text-[var(--av-text-secondary)]">Current self-check</p>
        <p className="text-3xl font-semibold mt-2">{answered ? `${score}/100` : '—'}</p>
        <p className="font-medium mt-2">{answered ? band : 'Answer the five questions to see your result.'}</p>
        <p className="text-sm mt-2 text-[var(--av-text-secondary)]">Answered {answered} of {questions.length}. Your result changes as you answer.</p>
      </div>
      {answered === questions.length && (
        <div className="mt-5 flex items-start gap-3 text-sm text-[var(--av-text-secondary)]"><CheckCircle2 size={18} className="text-[var(--av-success)] shrink-0 mt-0.5" /> Use this as a conversation starter. Avenize can connect the underlying work once your business is inside the workspace.</div>
      )}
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
