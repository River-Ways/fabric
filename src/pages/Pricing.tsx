import { AvenizeMark } from '../components/AvenizeMark'
import MarketingFooter from '../components/MarketingFooter'
import { formatCurrency } from '../lib/format'
import { useEffect, useState } from 'react'
import { Link, useNavigate, useSearchParams } from 'react-router-dom'
import { ArrowRight, Check, ChevronDown, Lock, LogOut, Menu, UserCircle, X } from 'lucide-react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { captureAttribution } from '../lib/attribution'
import { trackPageView, trackViewContent } from '../lib/metaPixel'

interface PricingTier {
  plan_code: string
  display_name: string
  tagline: string
  features: string[]
  monthly_cents: number
  yearly_cents: number
  usd_monthly_cents: number
  usd_yearly_cents: number
  is_founding_price: boolean
  founding_label: string | null
  is_popular: boolean
}

// Exported so the checkout surface (Premium) can seed the canonical prices
// immediately instead of hanging on a DB fetch that may never resolve. The
// pricing-constitution gate reads this declaration, so keep the shape and the
// plan_code/monthly_cents/yearly_cents values exactly as the DB seed states.
export const FALLBACK: PricingTier[] = [
  { plan_code: 'starter', display_name: 'Starter', tagline: 'One person running a simple operation', features: ['Core CRM & deals', 'Invoicing with VAT & WHT', 'Tasks & basic approvals', 'Up to 5 team members'], monthly_cents: 1500000, yearly_cents: 15000000, usd_monthly_cents: 1900, usd_yearly_cents: 19000, is_founding_price: true, founding_label: '2026 Founding Pricing', is_popular: false },
  { plan_code: 'team', display_name: 'Team', tagline: 'A small team working together', features: ['Everything in Starter', 'AI-assisted capture', 'Department groups', 'Up to 15 seats'], monthly_cents: 4800000, yearly_cents: 48000000, usd_monthly_cents: 5900, usd_yearly_cents: 59000, is_founding_price: true, founding_label: '2026 Founding Pricing', is_popular: false },
  { plan_code: 'business', display_name: 'Business', tagline: 'Multiple teams and departments', features: ['Everything in Team', 'Multi-location inventory', 'Approval workflows', 'Up to 30 seats'], monthly_cents: 11200000, yearly_cents: 112000000, usd_monthly_cents: 14900, usd_yearly_cents: 149000, is_founding_price: true, founding_label: '2026 Founding Pricing', is_popular: true },
  { plan_code: 'pro', display_name: 'Pro', tagline: 'A growing, complex organization', features: ['Everything in Business', 'Committees & OKRs', 'Advanced intelligence & risk', 'Up to 60 seats'], monthly_cents: 18600000, yearly_cents: 186000000, usd_monthly_cents: 29900, usd_yearly_cents: 299000, is_founding_price: true, founding_label: '2026 Founding Pricing', is_popular: false },
  { plan_code: 'scale', display_name: 'Scale', tagline: 'Large or multi-subsidiary operations', features: ['Everything in Pro', 'SSO & custom roles', 'Multi-subsidiary & audit trail', 'Dedicated support'], monthly_cents: 38000000, yearly_cents: 380000000, usd_monthly_cents: 69900, usd_yearly_cents: 699000, is_founding_price: true, founding_label: '2026 Founding Pricing', is_popular: false },
]

const money = (cents: number, currency: 'NGN' | 'USD') => formatCurrency(Math.round(cents / 100), currency)
const withVat = (cents: number) => Math.round(cents * 1.075)

function PricingNavbar() {
  const { session, signOut } = useAuth()
  const [mobileOpen, setMobileOpen] = useState(false)
  const close = () => setMobileOpen(false)
  return (
    <nav className="av-marketing-nav fixed top-0 left-0 right-0 z-50" aria-label="Main navigation">
      <div className="max-w-7xl mx-auto px-4 sm:px-6">
        <div className="av-marketing-nav__inner flex items-center justify-between gap-4">
          <Link to={session ? "/app" : "/"} className="flex items-center gap-2.5 min-h-11 font-semibold text-lg" style={{ color: 'var(--av-text)' }} onClick={close}>
            <AvenizeMark size={36} aria-label="avenize" className="text-[var(--av-color-forest)]" />
          </Link>
          <div className="hidden md:flex items-center gap-1">
            {session && <Link to="/app" className="av-marketing-nav__link">Business</Link>}
            <Link to="/pricing" className="av-marketing-nav__link">Pricing</Link>
            <Link to="/resources" className="av-marketing-nav__link">Resources</Link>
            <Link to="/answers" className="av-marketing-nav__link">Answers</Link>
          </div>
          <div className="flex items-center gap-2">
            {session ? (
              <>
                <Link to="/app/settings/profile" className="hidden sm:inline-flex items-center gap-2 min-h-10 px-3 rounded-[var(--av-radius-md)] text-sm" style={{ color: 'var(--av-text-secondary)' }} aria-label="Open profile">
                  <UserCircle size={18} />
                  <span className="max-w-40 truncate">{session.user.email || 'Account'}</span>
                </Link>
                <button onClick={() => void signOut()} className="hidden sm:inline-flex items-center gap-2 min-h-10 px-3 rounded-[var(--av-radius-md)] text-sm" style={{ color: 'var(--av-text-secondary)' }}>
                  <LogOut size={17} /> Sign out
                </button>
              </>
            ) : (
              <>
                <Link to="/login" className="hidden sm:inline-flex min-h-10 items-center px-3 text-sm" style={{ color: 'var(--av-text-secondary)' }}>Sign in</Link>
                <Link to="/signup" className="av-marketing-nav__cta hidden sm:inline-flex">Get started <ArrowRight size={15} /></Link>
              </>
            )}
            <button className="md:hidden min-h-11 min-w-11 grid place-items-center rounded-[var(--av-radius-md)]" style={{ color: 'var(--av-text)' }} onClick={() => setMobileOpen(!mobileOpen)} aria-label="Toggle navigation" aria-expanded={mobileOpen}>
              {mobileOpen ? <X size={20} /> : <Menu size={20} />}
            </button>
          </div>
        </div>
        {mobileOpen && (
          <div className="md:hidden av-marketing-mobile-menu">
            {session && <Link to="/app" onClick={close}>Business</Link>}
            <Link to="/pricing" onClick={close}>Pricing</Link>
            <Link to="/resources" onClick={close}>Resources</Link>
            <Link to="/answers" onClick={close}>Answers</Link>
            {session ? (
              <>
                <Link to="/app/settings/profile" onClick={close}>Profile</Link>
                <button onClick={() => { close(); void signOut() }}>Sign out</button>
              </>
            ) : (
              <>
                <Link to="/login" onClick={close}>Sign in</Link>
                <Link to="/signup" onClick={close}>Get started</Link>
              </>
            )}
          </div>
        )}
      </div>
    </nav>
  )
}

function Card({ tier, yearly, currency }: { tier: PricingTier; yearly: boolean; currency: 'NGN' | 'USD' }) {
  const navigate = useNavigate()
  const monthly = currency === 'USD'
    ? (yearly ? Math.round(tier.usd_yearly_cents / 12) : tier.usd_monthly_cents)
    : (yearly ? Math.round(tier.yearly_cents / 12) : tier.monthly_cents)
  const annual = currency === 'USD' ? tier.usd_yearly_cents : tier.yearly_cents
  const monthlyGross = currency === 'NGN' ? withVat(monthly) : monthly
  const go = () => navigate(`/upgrade?plan=${encodeURIComponent(tier.plan_code)}&billing=${yearly ? 'yearly' : 'monthly'}&currency=${currency}`)
  const featured = tier.is_popular
  return (
    <article className={`relative flex h-full flex-col rounded-3xl border p-6 sm:p-7 transition-all duration-200 hover:-translate-y-1 hover:shadow-xl ${featured ? 'border-[var(--av-primary)] bg-[var(--av-color-parchment)] shadow-lg ring-1 ring-[var(--av-primary)]/15' : 'border-[var(--av-border)] bg-[var(--av-color-parchment)] shadow-sm hover:border-[var(--av-border-strong)]'}`}>
      {featured && <span className="absolute -top-3 left-6 rounded-full bg-[var(--av-primary)] px-3 py-1 text-xs font-semibold text-[var(--av-color-parchment)] shadow-sm">Recommended for growing teams</span>}
      <div className="mb-5">
        <p className="text-xs font-semibold uppercase tracking-[0.16em] text-[var(--av-color-midnight-slate)]">{tier.plan_code === 'starter' ? 'Get organised' : tier.plan_code === 'team' ? 'Work together' : tier.plan_code === 'business' ? 'Run your business' : tier.plan_code === 'pro' ? 'Scale with control' : 'Operate at scale'}</p>
        <h3 className="mt-2 text-xl font-semibold tracking-tight text-[var(--av-text)]">{tier.display_name}</h3>
        <p className="mt-2 min-h-10 text-sm leading-6 text-[var(--av-color-midnight-slate)]">{tier.tagline}</p>
      </div>
      <div className="border-b border-[var(--av-border)] pb-5">
        <div className="flex flex-wrap items-baseline gap-x-2">
          <span className="text-3xl font-semibold tracking-tight text-[var(--av-text)] sm:text-[2rem]">{money(monthly, currency)}</span>
          <span className="text-sm text-[var(--av-color-midnight-slate)]">/ month</span>
        </div>
        {currency === 'NGN'
          ? <p className="mt-2 text-xs leading-5 text-[var(--av-color-midnight-slate)]">Before VAT. Checkout total: {money(monthlyGross, currency)}/month equivalent.</p>
          : <p className="mt-2 text-xs leading-5 text-[var(--av-color-midnight-slate)]">International pricing in USD.</p>}
        {yearly && <p className="mt-2 text-xs font-medium text-[var(--av-success)]">Billed annually at {money(annual, currency)}{currency === 'NGN' ? ' + VAT' : ''}</p>}
      </div>
      <div className="flex-1 pt-5">
        <p className="mb-4 text-xs font-semibold uppercase tracking-[0.12em] text-[var(--av-color-midnight-slate)]">Included</p>
        <ul className="space-y-3">
          {tier.features.map((feature, i) => <li key={i} className="flex items-start gap-2.5 text-sm leading-5 text-[var(--av-text-secondary)]"><span className="mt-0.5 grid h-5 w-5 shrink-0 place-items-center rounded-full bg-[var(--av-success-soft)] text-[var(--av-success)]"><Check size={12} strokeWidth={2.5}/></span><span>{feature}</span></li>)}
        </ul>
      </div>
      {tier.is_founding_price && tier.founding_label && <p className="mt-5 flex items-start gap-2 rounded-xl bg-[var(--av-surface-muted)] p-3 text-xs leading-5 text-[var(--av-color-midnight-slate)]"><Lock size={13} className="mt-0.5 shrink-0 text-[var(--av-color-midnight-slate)]"/><span><strong className="font-semibold text-[var(--av-color-obsidian)]">{tier.founding_label}.</strong> Your price stays locked while subscribed.</span></p>}
      <button onClick={go} className={`mt-6 inline-flex min-h-12 w-full items-center justify-center gap-2 rounded-xl px-4 text-sm font-semibold transition focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--av-primary)] ${featured ? 'bg-[var(--av-primary)] text-[var(--av-color-parchment)] shadow-sm hover:opacity-90' : 'border border-[var(--av-border)] bg-[var(--av-color-parchment)] text-[var(--av-text)] hover:border-[var(--av-border-strong)] hover:bg-[var(--av-surface-2)]'}`}>Choose {tier.display_name}<ArrowRight size={16}/></button>
    </article>
  )
}

export default function Pricing() {
  const [params, setParams] = useSearchParams()
  const [tiers, setTiers] = useState(FALLBACK)
  const [yearly, setYearly] = useState(true)
  const [open, setOpen] = useState<number | null>(null)
  const [loading, setLoading] = useState(true)
  const [loadFailed, setLoadFailed] = useState(false)
  const currency: 'NGN' | 'USD' = params.get('currency') === 'USD' ? 'USD' : 'NGN'

  useEffect(() => {
    captureAttribution(); trackPageView(); trackViewContent('pricing')
    let active = true
    setLoading(true)
    setLoadFailed(false)
    supabase.rpc('get_pricing_tiers').then(({ data, error }) => {
      if (!active) return
      if (error) setLoadFailed(true)
      else if (Array.isArray(data) && data.length) setTiers(data as PricingTier[])
      setLoading(false)
    })
    return () => { active = false }
  }, [])
  const setCurrency = (next: 'NGN' | 'USD') => setParams({ currency: next })
  const faqs = [
    ['How do I pay?', 'Nigerian businesses use Paystack for NGN checkout. International customers use Paddle for USD checkout, including localized tax handling where applicable.'],
    ['Is VAT included?', 'Nigerian prices are before 7.5% VAT and the checkout shows the gross amount. International USD checkout does not add Nigerian VAT.'],
    ['When does my subscription become active?', 'Your subscription activates only after the payment provider webhook is verified server-side by Avenize.'],
    ['Can I change plans later?', 'Yes. You can upgrade or downgrade according to the subscription rules shown in your account.'],
    ['Is there a free trial?', 'No. Avenize is paid from the first subscription payment.'],
  ]
  return (
    <div data-avenize-surface="public" data-avenize-perspective="see-understand-decide-act-learn-improve" className="av-pricing-page min-h-screen bg-[var(--av-color-parchment)] text-[var(--av-text)]">
      <PricingNavbar />
      <main>
        <section className="relative overflow-hidden border-b border-[var(--av-border)] bg-[var(--av-color-parchment)] px-4 pb-10 pt-28 sm:pb-14 sm:pt-32">
          <div aria-hidden="true" className="pointer-events-none absolute inset-0 overflow-hidden">
            <div className="absolute -right-24 -top-36 h-96 w-96 rounded-full bg-[var(--av-primary)]/8 blur-3xl"/>
            <div className="absolute -left-32 top-24 h-72 w-72 rounded-full bg-[var(--av-success-soft)] blur-3xl"/>
          </div>
          <div className="relative mx-auto max-w-4xl text-center">
            <span className="inline-flex items-center gap-2 rounded-full border border-[var(--av-border)] bg-[var(--av-color-parchment)] px-3.5 py-1.5 text-xs font-semibold text-[var(--av-color-midnight-slate)] shadow-sm"><span className="h-1.5 w-1.5 rounded-full bg-[var(--av-primary)]"/> Straightforward plans. No surprises.</span>
            <h1 className="mx-auto mt-6 max-w-3xl text-4xl font-semibold tracking-[-0.045em] text-[var(--av-text)] sm:text-5xl lg:text-6xl">One business. <span className="text-[var(--av-primary)]">Everything in sync.</span></h1>
            <p className="mx-auto mt-5 max-w-2xl text-base leading-7 text-[var(--av-color-midnight-slate)] sm:text-lg sm:leading-8">Choose the level of support your business needs today. Bring customers, projects, people and finances into one clear place as you grow.</p>
            <div className="mt-8 flex flex-col items-center gap-4">
              <div className="inline-flex flex-wrap items-center justify-center gap-1 rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface-muted)] p-1.5">
                <button onClick={() => setCurrency('NGN')} aria-pressed={currency === 'NGN'} className={`min-h-10 rounded-xl px-4 text-sm font-medium transition ${currency === 'NGN' ? 'bg-[var(--av-color-parchment)] text-[var(--av-text)] shadow-sm ring-1 ring-[var(--av-border)]' : 'text-[var(--av-color-midnight-slate)] hover:text-[var(--av-color-obsidian)]'}`}>Nigeria · NGN</button>
                <button onClick={() => setCurrency('USD')} aria-pressed={currency === 'USD'} className={`min-h-10 rounded-xl px-4 text-sm font-medium transition ${currency === 'USD' ? 'bg-[var(--av-color-parchment)] text-[var(--av-text)] shadow-sm ring-1 ring-[var(--av-border)]' : 'text-[var(--av-color-midnight-slate)] hover:text-[var(--av-color-obsidian)]'}`}>International · USD</button>
              </div>
              <div className="flex items-center gap-3">
                <span className={`text-sm ${!yearly ? 'font-semibold text-[var(--av-text)]' : 'text-[var(--av-color-midnight-slate)]'}`}>Monthly</span>
                <button type="button" role="switch" aria-checked={yearly} aria-label="Toggle annual billing" onClick={() => setYearly(!yearly)} className={`relative h-7 w-12 rounded-full transition ${yearly ? 'bg-[var(--av-primary)]' : 'bg-black/20'}`}><span className={`absolute top-1 h-5 w-5 rounded-full bg-[var(--av-color-parchment)] shadow-sm transition-all ${yearly ? 'left-6' : 'left-1'}`}/></button>
                <span className={`text-sm ${yearly ? 'font-semibold text-[var(--av-text)]' : 'text-[var(--av-color-midnight-slate)]'}`}>Yearly</span>
                <span className="rounded-full bg-[var(--av-success-soft)] px-2.5 py-1 text-xs font-semibold text-[var(--av-success)]">Save ~17%</span>
              </div>
            </div>
          </div>
        </section>
        <section className="px-4 py-10 sm:py-14">
          <div className="mx-auto max-w-6xl">
            <div className="mb-7 flex flex-col gap-2 sm:flex-row sm:items-end sm:justify-between">
              <div><h2 className="text-2xl font-semibold tracking-tight sm:text-3xl">Find your fit</h2><p className="mt-2 max-w-xl text-sm leading-6 text-[var(--av-color-midnight-slate)]">Every plan gives your team one connected workspace. Choose based on the size and complexity of your operation.</p></div>
              <p className="text-xs text-[var(--av-color-midnight-slate)]">Secure checkout · No free trial</p>
            </div>
            {loadFailed && <div role="alert" className="mb-6 flex flex-col gap-3 rounded-2xl border border-[var(--av-color-solar-gold)]/30 bg-[var(--av-warning-soft)] p-4 text-sm text-[var(--av-color-obsidian)] sm:flex-row sm:items-center sm:justify-between"><span>We couldn’t refresh current pricing. The last published prices are shown.</span><button onClick={() => window.location.reload()} className="font-semibold underline underline-offset-4">Try again</button></div>}
            {loading
              ? <div className="grid gap-5 sm:grid-cols-2 xl:grid-cols-3" aria-busy="true" aria-label="Loading pricing plans">{Array.from({ length: 5 }).map((_, i) => <div key={i} className="h-[31rem] animate-pulse rounded-3xl border border-[var(--av-border)] bg-[var(--av-color-parchment)]"/> )}</div>
              : <div className="grid items-stretch gap-5 sm:grid-cols-2 xl:grid-cols-3">{tiers.map(tier => <Card key={tier.plan_code} tier={tier} yearly={yearly} currency={currency}/>)}</div>}
            <div className="mt-7 flex flex-col gap-3 rounded-2xl border border-[var(--av-border)] bg-[var(--av-color-parchment)] p-5 sm:flex-row sm:items-center sm:justify-between sm:px-6">
              <div><p className="text-sm font-semibold text-[var(--av-text)]">Need help choosing?</p><p className="mt-1 text-sm text-[var(--av-color-midnight-slate)]">Start with the way your business works today. You can change plans as your needs evolve.</p></div>
              <Link to="/answers" className="inline-flex min-h-10 shrink-0 items-center gap-2 text-sm font-semibold text-[var(--av-primary)] hover:underline">Explore answers <ArrowRight size={15}/></Link>
            </div>
          </div>
        </section>
        <section className="border-y border-[var(--av-border)] bg-[var(--av-color-parchment)] px-4 py-14 sm:py-16">
          <div className="mx-auto max-w-3xl">
            <div className="text-center"><p className="text-xs font-semibold uppercase tracking-[0.16em] text-[var(--av-primary)]">Good to know</p><h2 className="mt-3 text-3xl font-semibold tracking-tight">Clear answers before you commit</h2><p className="mx-auto mt-3 max-w-xl text-sm leading-6 text-[var(--av-color-midnight-slate)]">The important details about billing, activation and changing plans.</p></div>
            <div className="mt-8 divide-y divide-black/8 border-y border-[var(--av-border)]">
              {faqs.map(([question, answer], i) => <div key={question} className="py-1"><button onClick={() => setOpen(open === i ? null : i)} aria-expanded={open === i} className="flex min-h-14 w-full items-center justify-between gap-4 py-3 text-left text-sm font-semibold text-[var(--av-text)]"><span>{question}</span><ChevronDown size={18} className={`shrink-0 text-[var(--av-color-midnight-slate)] transition-transform ${open === i ? 'rotate-180' : ''}`}/></button>{open === i && <p className="max-w-2xl pb-5 pr-8 text-sm leading-6 text-[var(--av-color-midnight-slate)]">{answer}</p>}</div>)}
            </div>
            <p className="mt-6 text-center text-xs leading-5 text-[var(--av-color-midnight-slate)]">Nigerian prices are shown before 7.5% VAT; the checkout confirms the payable total. International plans are priced in USD.</p>
          </div>
        </section>
      </main>
      <MarketingFooter />
    </div>
  )

}
