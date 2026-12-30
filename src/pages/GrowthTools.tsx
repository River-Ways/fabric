import { useEffect, useMemo, useState } from 'react'
import MarketingFooter from '../components/MarketingFooter'
import { AvenizeMark } from '../components/AvenizeMark'
import { Link, useNavigate } from 'react-router-dom'
import { ArrowRight, Calculator, CheckCircle2, Gauge, LineChart, LockKeyhole, Sparkles } from 'lucide-react'
import { captureAttribution } from '../lib/attribution'
import { useAuth } from '../lib/AuthContext'
import { getPendingGrowthResult, hasUsedAnonymousGrowthSession, saveAnonymousGrowthResult } from '../lib/growthToolAccess'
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
  const { session } = useAuth()
  useEffect(() => {
    captureAttribution()
    document.title = 'Free Business Tools & Calculators | Avenize'
    setMeta('description', 'Free business calculators for profit margin, break-even, ROI, cash runway, sales conversion, customer lifetime value and business health.')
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
            <ToolBody id={active} toolTitle={selected.title} authenticated={!!session} />
          </div>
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

function Result({ label, value, note, toolId, toolTitle, authenticated, ready }: { label: string; value: string; note: string; toolId: ToolId; toolTitle: string; authenticated: boolean; ready: boolean }) {
  const navigate = useNavigate()
  const [handoffError, setHandoffError] = useState('')
  const pending = getPendingGrowthResult()
  const alreadyUsed = hasUsedAnonymousGrowthSession()

  if (!ready) {
    return <div className="mt-6 rounded-2xl border border-[var(--av-border)] p-5 text-sm text-[var(--av-text-secondary)]">Enter the required figures above to prepare your result.</div>
  }

  if (authenticated) {
    return (
      <div className="mt-6 rounded-2xl bg-[var(--av-primary-soft)] p-5">
        <p className="text-xs uppercase tracking-[.12em] text-[var(--av-text-secondary)]">{label}</p>
        <p className="text-3xl font-semibold mt-2">{value}</p>
        <p className="text-sm mt-2 text-[var(--av-text-secondary)]">{note}</p>
      </div>
    )
  }

  const continueToSignup = () => {
    if (pending) {
      navigate('/signup?redirect=/growth/result')
      return
    }
    if (alreadyUsed) {
      navigate('/signup?redirect=/growth')
      return
    }
    const saved = saveAnonymousGrowthResult({ toolId, toolTitle, label, value, note })
    if (saved) navigate('/signup?redirect=/growth/result')
    else setHandoffError('We could not safely preserve this result in your browser. Please enable browser storage or try another browser.')
  }

  return (
    <div className="mt-6 rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-5 sm:p-6">
      <div className="flex items-center gap-2 text-sm font-semibold text-[var(--av-primary)]"><LockKeyhole size={16} /> {pending ? 'Your result is saved for signup' : alreadyUsed ? 'Your free anonymous session has been used' : 'Your result is ready'}</div>
      <h3 className="text-xl font-semibold mt-3">{pending ? 'Continue to reveal your result' : alreadyUsed ? 'Create your free account to continue' : 'Create your free account to reveal it'}</h3>
      <p className="text-sm leading-6 mt-2 text-[var(--av-text-secondary)]">
        {alreadyUsed && !pending
          ? 'You have used your one anonymous session in this browser. Sign up to continue using the tools and see your results.'
          : 'Your completed result is held while you create your free Avenize account. You will return to this result after registration and email confirmation.'}
      </p>
      {handoffError && <p role="alert" className="text-sm mt-3 text-[var(--av-danger)]">{handoffError}</p>}
      <button onClick={continueToSignup} className="mt-5 inline-flex min-h-11 items-center justify-center gap-2 rounded-xl px-5 bg-[var(--av-primary)] text-white font-semibold">
        Create my free account <ArrowRight size={16} />
      </button>
      <p className="text-xs mt-3 text-[var(--av-text-secondary)]">No payment required. Your first result is free after signup.</p>
      <p className="text-xs mt-2 text-[var(--av-text-secondary)]">Your formatted result stays in this browser for up to 30 minutes while you confirm your email. It is not yet saved to your Avenize workspace.</p>
    </div>
  )
}

function ToolBody({ id, toolTitle, authenticated }: { id: ToolId; toolTitle: string; authenticated: boolean }) {
  const [values, setValues] = useState<Record<string, string>>({})
  const set = (key: string) => (value: string) => setValues((prev) => ({ ...prev, [key]: value }))
  const v = (key: string) => n(values[key] ?? '')

  if (id === 'margin') {
    const revenue = v('revenue'), profit = v('profit')
    const result = revenue > 0 ? (profit / revenue) * 100 : 0
    return <><div className="grid sm:grid-cols-2 gap-4"><Field label="Revenue" value={values.revenue ?? ''} onChange={set('revenue')} /><Field label="Profit" value={values.profit ?? ''} onChange={set('profit')} /></div><Result toolId={id} toolTitle={toolTitle} authenticated={authenticated} ready={values.revenue !== undefined && values.profit !== undefined && revenue > 0} label="Profit margin" value={`${result.toFixed(1)}%`} note="Calculated as profit ÷ revenue. Use your accounting definition of profit consistently." /></>
  }

  if (id === 'breakEven') {
    const fixed = v('fixed'), price = v('price'), variable = v('variable')
    const contribution = price - variable
    const units = contribution > 0 ? fixed / contribution : 0
    return <><div className="grid sm:grid-cols-3 gap-4"><Field label="Fixed costs" value={values.fixed ?? ''} onChange={set('fixed')} /><Field label="Price per unit" value={values.price ?? ''} onChange={set('price')} /><Field label="Variable cost per unit" value={values.variable ?? ''} onChange={set('variable')} /></div><Result toolId={id} toolTitle={toolTitle} authenticated={authenticated} ready={values.fixed !== undefined && values.price !== undefined && values.variable !== undefined && fixed >= 0 && price > variable && price > 0} label="Break-even units" value={contribution > 0 ? units.toFixed(0) : '—'} note="Requires a positive contribution margin per unit." /></>
  }

  if (id === 'roi') {
    const gain = v('gain'), cost = v('cost')
    const result = cost > 0 ? ((gain - cost) / cost) * 100 : 0
    return <><div className="grid sm:grid-cols-2 gap-4"><Field label="Value returned" value={values.gain ?? ''} onChange={set('gain')} /><Field label="Investment cost" value={values.cost ?? ''} onChange={set('cost')} /></div><Result toolId={id} toolTitle={toolTitle} authenticated={authenticated} ready={values.gain !== undefined && values.cost !== undefined && cost > 0} label="ROI" value={`${result.toFixed(1)}%`} note="ROI = (value returned − investment cost) ÷ investment cost." /></>
  }

  if (id === 'runway') {
    const cash = v('cash'), burn = v('burn')
    const months = burn > 0 ? cash / burn : 0
    return <><div className="grid sm:grid-cols-2 gap-4"><Field label="Cash available" value={values.cash ?? ''} onChange={set('cash')} /><Field label="Average monthly net burn" value={values.burn ?? ''} onChange={set('burn')} /></div><Result toolId={id} toolTitle={toolTitle} authenticated={authenticated} ready={values.cash !== undefined && values.burn !== undefined && cash >= 0 && burn > 0} label="Estimated runway" value={burn > 0 ? `${months.toFixed(1)} months` : '—'} note="This is a simple cash ÷ monthly burn estimate, not a forecast." /></>
  }

  if (id === 'conversion') {
    const leads = v('leads'), wins = v('wins')
    const result = leads > 0 ? (wins / leads) * 100 : 0
    return <><div className="grid sm:grid-cols-2 gap-4"><Field label="Qualified leads" value={values.leads ?? ''} onChange={set('leads')} /><Field label="Won customers" value={values.wins ?? ''} onChange={set('wins')} /></div><Result toolId={id} toolTitle={toolTitle} authenticated={authenticated} ready={values.leads !== undefined && values.wins !== undefined && leads > 0 && wins >= 0 && wins <= leads} label="Conversion rate" value={`${result.toFixed(1)}%`} note="Uses the period and definition you enter; keep both consistent when comparing periods." /></>
  }

  if (id === 'clv') {
    const value = v('value'), purchases = v('purchases'), years = v('years')
    const result = value * purchases * years
    return <><div className="grid sm:grid-cols-3 gap-4"><Field label="Average order value" value={values.value ?? ''} onChange={set('value')} /><Field label="Purchases per year" value={values.purchases ?? ''} onChange={set('purchases')} /><Field label="Average relationship years" value={values.years ?? ''} onChange={set('years')} /></div><Result toolId={id} toolTitle={toolTitle} authenticated={authenticated} ready={values.value !== undefined && values.purchases !== undefined && values.years !== undefined && value >= 0 && purchases > 0 && years > 0} label="Estimated customer value" value={formatNumber(result, { maximumFractionDigits: 0 })} note="A simple revenue-based estimate; it does not subtract service or acquisition costs." /></>
  }

  return <HealthCheck authenticated={authenticated} toolTitle={toolTitle} />
}

function HealthCheck({ authenticated, toolTitle }: { authenticated: boolean; toolTitle: string }) {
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
      {answered === questions.length ? (
        <Result toolId="health" toolTitle={toolTitle} authenticated={authenticated} ready={answered === questions.length} label="Business visibility score" value={`${score}/100`} note={`${band}. Based on your five answers; this is a self-assessment, not a measurement of your business records.`} />
      ) : (
        <div className="mt-6 rounded-2xl border border-[var(--av-border)] p-5">
          <p className="font-medium">Your assessment is in progress</p>
          <p className="text-sm mt-2 text-[var(--av-text-secondary)]">Answer all five questions to complete your one free session. Your result will be revealed after you create your free account.</p>
          <p className="text-xs mt-3 text-[var(--av-text-secondary)]">Answered {answered} of {questions.length}.</p>
        </div>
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
