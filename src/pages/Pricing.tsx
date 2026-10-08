import { AvenizeMark } from '../components/AvenizeMark'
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
            <AvenizeMark size={36} aria-label="Avenize" className="text-[var(--av-text)]" />
            Avenize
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
  return <div className="rounded-2xl p-6 relative bg-white border transition" style={{ borderColor: tier.is_popular ? 'var(--av-primary)' : '#E8EAED', borderWidth: tier.is_popular ? 2 : 1 }}>
    {tier.is_popular && <span className="absolute -top-3 left-1/2 -translate-x-1/2 px-3 py-1 rounded-full text-xs font-medium text-white bg-[var(--av-primary)]">Most popular</span>}
    <h3 className="font-bold text-lg text-black">{tier.display_name}</h3><p className="text-xs text-black/50 mb-4">{tier.tagline}</p>
    <div className="mb-1"><span className="text-3xl font-bold text-black">{money(monthly, currency)}</span><span className="text-sm text-black/55">/month</span></div>
    {currency === 'NGN' ? <p className="text-xs text-black/55 mb-3">+ 7.5% VAT · checkout total {money(monthlyGross, currency)}/month equivalent</p> : <p className="text-xs text-black/55 mb-3">International USD pricing · no Nigerian VAT added</p>}
    {yearly && <p className="text-xs text-[var(--av-success)] mb-3">Billed yearly · {money(annual, currency)}{currency === 'NGN' ? ' + VAT' : ''}</p>}
    {tier.is_founding_price && tier.founding_label && <div className="flex gap-1.5 items-center mb-4 text-xs text-[var(--av-primary)]"><Lock size={11}/> {tier.founding_label} — price locked while subscribed</div>}
    <ul className="space-y-2 mb-6">{tier.features.map((f, i) => <li key={i} className="flex gap-2 text-sm text-black/65"><Check size={14} className="mt-0.5 text-[var(--av-success)] shrink-0"/>{f}</li>)}</ul>
    <button onClick={go} className={`w-full min-h-11 py-2.5 rounded-lg text-sm font-medium ${tier.is_popular ? 'bg-[var(--av-primary)] text-white' : 'bg-[#F8F9FA] text-black border border-black/10'}`}>Continue to checkout <ArrowRight size={15} className="inline ml-1"/></button>
  </div>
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
  return <div data-avenize-surface="public" data-avenize-perspective="see-understand-decide-act-learn-improve" className="min-h-screen bg-white"><PricingNavbar />
    <section className="pt-24 pb-14 px-4 bg-[#F8F9FA]"><div className="max-w-5xl mx-auto text-center"><Link to="/" className="inline-flex items-center gap-2 min-h-11 px-2 -mx-2 text-2xl font-semibold" style={{ color: "var(--av-text)" }}><AvenizeMark size={32} aria-label="Avenize" />Avenize</Link><h1 className="text-4xl sm:text-5xl font-bold text-black mt-8 mb-4">Simple, honest pricing</h1><p className="text-lg text-black/60 mb-7">Choose a paid plan. Pay securely with the payment provider for your billing region. Start using Avenize after server-side payment verification.</p><div className="inline-flex rounded-full p-1 bg-white border border-black/10 mb-4"><button onClick={() => setCurrency('NGN')} className={`px-5 min-h-11 rounded-full text-sm ${currency === 'NGN' ? 'bg-[var(--av-primary)] text-white' : 'text-black/60'}`}>Nigeria · NGN</button><button onClick={() => setCurrency('USD')} className={`px-5 min-h-11 rounded-full text-sm ${currency === 'USD' ? 'bg-[var(--av-primary)] text-white' : 'text-black/60'}`}>International · USD</button></div><div><span className="inline-flex rounded-full p-1 bg-white border border-black/10"><button onClick={() => setYearly(false)} className={`px-5 min-h-11 rounded-full text-sm ${!yearly ? 'bg-[var(--av-primary)] text-white' : 'text-black/60'}`}>Monthly</button><button onClick={() => setYearly(true)} className={`px-5 min-h-11 rounded-full text-sm ${yearly ? 'bg-[var(--av-primary)] text-white' : 'text-black/60'}`}>Yearly · save ~17%</button></span></div></div></section>
    <section className="py-16 px-4"><div className="max-w-6xl mx-auto">
      {loadFailed && <div role="alert" className="mb-6 rounded-xl bg-[var(--av-warning-soft)] p-4 text-sm text-[var(--av-text)]">We could not load the latest prices, so the amounts shown are the last published ones. <button onClick={() => window.location.reload()} className="font-medium text-[var(--av-primary)] underline underline-offset-4">Reload prices</button></div>}
      {loading ? <div className="grid sm:grid-cols-2 lg:grid-cols-5 gap-4" aria-busy="true" aria-label="Loading pricing plans">{Array.from({ length: 5 }).map((_, i) => <div key={i} className="h-64 rounded-2xl bg-[var(--av-surface-2)] animate-pulse" />)}</div>
        : <div className="grid sm:grid-cols-2 lg:grid-cols-5 gap-4">{tiers.map(t => <Card key={t.plan_code} tier={t} yearly={yearly} currency={currency}/>)}</div>}
    </div></section>
    <section className="py-16 px-4 bg-[#F8F9FA]"><div className="max-w-3xl mx-auto"><h2 className="text-3xl font-bold text-black mb-8 text-center">Questions</h2>{faqs.map(([q,a], i) => <div key={q} className="mb-3 rounded-xl bg-white p-5"><button onClick={() => setOpen(open === i ? null : i)} className="w-full min-h-11 flex justify-between items-center gap-3 text-left font-medium text-black"><span>{q}</span><ChevronDown size={20} className={open === i ? 'rotate-180' : ''}/></button>{open === i && <p className="mt-4 text-sm text-black/60">{a}</p>}</div>)}</div></section>
  </div>
}
