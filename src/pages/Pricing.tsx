import { useEffect, useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { ArrowRight, Check, ChevronDown, Globe2, Lock } from 'lucide-react'
import { supabase } from '../lib/supabase'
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

type CountryOption = { country_code: string; country_name: string; currency_code: string }
type RegionalPlan = { plan_code: string; currency_code: string; amount_minor: number; tax_inclusive: boolean }

const FALLBACK: PricingTier[] = [
  { plan_code: 'starter', display_name: 'Starter', tagline: 'One person running a simple operation', features: ['Core CRM & deals', 'Invoicing with VAT & WHT', 'Tasks & basic approvals', 'Up to 5 team members'], monthly_cents: 1500000, yearly_cents: 15000000, usd_monthly_cents: 1900, usd_yearly_cents: 19000, is_founding_price: true, founding_label: '2026 Founding Pricing', is_popular: false },
  { plan_code: 'team', display_name: 'Team', tagline: 'A small team working together', features: ['Everything in Starter', 'AI-assisted capture', 'Department groups', 'Up to 15 seats'], monthly_cents: 4800000, yearly_cents: 48000000, usd_monthly_cents: 5900, usd_yearly_cents: 59000, is_founding_price: true, founding_label: '2026 Founding Pricing', is_popular: false },
  { plan_code: 'business', display_name: 'Business', tagline: 'Multiple teams and departments', features: ['Everything in Team', 'Multi-location inventory', 'Approval workflows', 'Up to 30 seats'], monthly_cents: 11200000, yearly_cents: 112000000, usd_monthly_cents: 14900, usd_yearly_cents: 149000, is_founding_price: true, founding_label: '2026 Founding Pricing', is_popular: true },
  { plan_code: 'pro', display_name: 'Pro', tagline: 'A growing, complex organization', features: ['Everything in Business', 'Committees & OKRs', 'Advanced intelligence & risk', 'Up to 60 seats'], monthly_cents: 18600000, yearly_cents: 186000000, usd_monthly_cents: 29900, usd_yearly_cents: 299000, is_founding_price: true, founding_label: '2026 Founding Pricing', is_popular: false },
  { plan_code: 'scale', display_name: 'Scale', tagline: 'Large or multi-subsidiary operations', features: ['Everything in Pro', 'SSO & custom roles', 'Multi-subsidiary & audit trail', 'Dedicated support'], monthly_cents: 38000000, yearly_cents: 380000000, usd_monthly_cents: 69900, usd_yearly_cents: 699000, is_founding_price: true, founding_label: '2026 Founding Pricing', is_popular: false },
]

const money = (minor: number, currency: string) => new Intl.NumberFormat(undefined, { style: 'currency', currency, minimumFractionDigits: 0, maximumFractionDigits: 0 }).format(Math.round(minor / 100))
const withVat = (minor: number) => Math.round(minor * 1.075)

function Card({ tier, regionalPlan, yearly }: { tier: PricingTier; regionalPlan?: RegionalPlan; yearly: boolean }) {
  const navigate = useNavigate()
  const currency = regionalPlan?.currency_code ?? 'USD'
  const localMinor = regionalPlan?.amount_minor ?? (currency === 'NGN' ? (yearly ? tier.yearly_cents : tier.monthly_cents) : (yearly ? tier.usd_yearly_cents : tier.usd_monthly_cents))
  const monthly = yearly ? Math.round(localMinor / 12) : localMinor
  const annual = yearly ? localMinor : Math.round(localMinor * 12)
  const monthlyGross = currency === 'NGN' && !(regionalPlan?.tax_inclusive ?? false) ? withVat(monthly) : monthly
  const go = () => navigate(`/upgrade?plan=${encodeURIComponent(tier.plan_code)}&billing=${yearly ? 'yearly' : 'monthly'}&currency=${encodeURIComponent(currency)}`)
  return <div className="rounded-2xl p-6 relative bg-white border transition" style={{ borderColor: tier.is_popular ? 'var(--av-primary)' : '#E8EAED', borderWidth: tier.is_popular ? 2 : 1 }}>
    {tier.is_popular && <span className="absolute -top-3 left-1/2 -translate-x-1/2 px-3 py-1 rounded-full text-xs font-medium text-white bg-[var(--av-primary)]">Most popular</span>}
    <h3 className="font-bold text-lg text-black">{tier.display_name}</h3><p className="text-xs text-black/50 mb-4">{tier.tagline}</p>
    <div className="mb-1"><span className="text-3xl font-bold text-black">{money(monthly, currency)}</span><span className="text-sm text-black/55">/month</span></div>
    {currency === 'NGN' ? <p className="text-xs text-black/55 mb-3">+ 7.5% VAT · checkout total {money(monthlyGross, currency)}/month equivalent</p> : <p className="text-xs text-black/55 mb-3">Regional international pricing · {currency}</p>}
    {yearly && <p className="text-xs text-[var(--av-success)] mb-3">Billed yearly · {money(annual, currency)}{currency === 'NGN' && !(regionalPlan?.tax_inclusive ?? false) ? ' + VAT' : ''}</p>}
    {tier.is_founding_price && tier.founding_label && <div className="flex gap-1.5 items-center mb-4 text-xs text-[var(--av-primary)]"><Lock size={11}/> {tier.founding_label} — price locked while subscribed</div>}
    <ul className="space-y-2 mb-6">{tier.features.map((f, i) => <li key={i} className="flex gap-2 text-sm text-black/65"><Check size={14} className="mt-0.5 text-[var(--av-success)] shrink-0"/>{f}</li>)}</ul>
    <button onClick={go} className={`w-full py-2.5 rounded-lg text-sm font-medium ${tier.is_popular ? 'bg-[var(--av-primary)] text-white' : 'bg-[#F8F9FA] text-black border border-black/10'}`}>Continue to checkout <ArrowRight size={15} className="inline ml-1"/></button>
  </div>
}

export default function Pricing() {
  const [countries, setCountries] = useState<CountryOption[]>([])
  const [country, setCountry] = useState(() => localStorage.getItem('avenize_pricing_country') || '')
  const [regionalPlans, setRegionalPlans] = useState<RegionalPlan[]>([])
  const [tiers, setTiers] = useState(FALLBACK)
  const [yearly, setYearly] = useState(true)
  const [open, setOpen] = useState<number | null>(null)
  const selectedCountry = countries.find(item => item.country_code === country)
  const currency = regionalPlans[0]?.currency_code ?? selectedCountry?.currency_code ?? 'NGN'

  useEffect(() => {
    captureAttribution(); trackPageView(); trackViewContent('pricing')
    let active = true
    Promise.all([
      supabase.rpc('get_public_country_options'),
      supabase.rpc('get_pricing_tiers'),
      fetch('/api/region', { headers: { accept: 'application/json' } }).then(async response => response.ok ? await response.json() : null).catch(() => null),
    ]).then(([countryResult, tierResult, regionResult]) => {
      if (!active) return
      if (!countryResult.error && Array.isArray(countryResult.data)) {
        const options = countryResult.data as CountryOption[]
        setCountries(options)
        if (!country || !options.some(item => item.country_code === country)) {
          const edgeCountry = typeof regionResult?.country_code === 'string' ? regionResult.country_code : ''
          const browserCountry = (navigator.language.split('-')[1] || '').toUpperCase()
          const detected = options.find(item => item.country_code === edgeCountry)?.country_code ?? options.find(item => item.country_code === browserCountry)?.country_code ?? 'NG'
          setCountry(detected)
          localStorage.setItem('avenize_pricing_country', detected)
        }
      }
      if (!tierResult.error && Array.isArray(tierResult.data) && tierResult.data.length) setTiers(tierResult.data as PricingTier[])
    })
    return () => { active = false }
  }, [])

  useEffect(() => {
    if (!country) return
    let active = true
    supabase.rpc('get_public_regional_pricing', { p_country_code: country, p_billing_cycle: yearly ? 'yearly' : 'monthly' }).then(({ data, error }) => {
      if (active && !error && data?.plans) setRegionalPlans(data.plans as RegionalPlan[])
    })
    localStorage.setItem('avenize_pricing_country', country)
    return () => { active = false }
  }, [country, yearly])

  const changeCountry = (next: string) => setCountry(next)
  const faqs = [
    ['How do I pay?', 'Avenize uses the payment method available for your resolved business region. Checkout resolves the server-side plan, currency and amount; the browser never supplies a trusted price.'],
    ['Is tax included?', 'Tax treatment is determined by the resolved regional pricing and checkout context. The checkout shows the applicable total before payment.'],
    ['When does my subscription become active?', 'Your subscription activates after Avenize verifies the successful payment server-side.'],
    ['Can I change plans later?', 'Yes. You can upgrade or downgrade according to the subscription rules shown in your account.'],
    ['Is there a free trial?', 'No. Avenize is paid from the first subscription payment.'],
  ]
  return <div className="min-h-screen bg-white">
    <section className="pt-24 pb-14 px-4 bg-[#F8F9FA]"><div className="max-w-5xl mx-auto text-center"><Link to="/" className="text-2xl font-semibold text-black">Avenize</Link><h1 className="text-4xl sm:text-5xl font-bold text-black mt-8 mb-4">Pricing for your business region</h1><p className="text-lg text-black/60 mb-7">Select your business country. Avenize uses the regional pricing context for currency and checkout rules.</p><div className="inline-flex items-center gap-2 rounded-full p-1 bg-white border border-black/10 mb-5"><Globe2 size={16} className="ml-3 text-black/50"/><select aria-label="Business country" value={country} onChange={e => changeCountry(e.target.value)} className="bg-transparent px-2 py-2 pr-5 text-sm font-medium text-black outline-none">{countries.map(item => <option key={item.country_code} value={item.country_code}>{item.country_name} · {item.currency_code}</option>)}</select></div><div><span className="inline-flex rounded-full p-1 bg-white border border-black/10"><button onClick={() => setYearly(false)} className={`px-5 py-2 rounded-full text-sm ${!yearly ? 'bg-[var(--av-primary)] text-white' : 'text-black/60'}`}>Monthly</button><button onClick={() => setYearly(true)} className={`px-5 py-2 rounded-full text-sm ${yearly ? 'bg-[var(--av-primary)] text-white' : 'text-black/60'}`}>Yearly · save ~17%</button></span></div><p className="text-xs text-black/45 mt-3">Resolved currency: {currency} · country selection is a pricing signal, not legal/tax authority.</p></div></section>
    <section className="py-16 px-4"><div className="max-w-6xl mx-auto grid sm:grid-cols-2 lg:grid-cols-5 gap-4">{tiers.map(t => <Card key={t.plan_code} tier={t} yearly={yearly} regionalPlan={regionalPlans.find(p => p.plan_code === t.plan_code)}/>)}</div></section>
    <section className="py-16 px-4 bg-[#F8F9FA]"><div className="max-w-3xl mx-auto"><h2 className="text-3xl font-bold text-black mb-8 text-center">Questions</h2>{faqs.map(([q,a], i) => <div key={q} className="mb-3 rounded-xl bg-white p-5"><button onClick={() => setOpen(open === i ? null : i)} className="w-full flex justify-between text-left font-medium text-black"><span>{q}</span><ChevronDown size={20} className={open === i ? 'rotate-180' : ''}/></button>{open === i && <p className="mt-4 text-sm text-black/60">{a}</p>}</div>)}</div></section>
  </div>
}