import { useEffect, useState } from 'react'
import { Link, useNavigate, useSearchParams } from 'react-router-dom'
import { ArrowRight, Check, ChevronDown, Lock } from 'lucide-react'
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

const money = (cents: number, currency: 'NGN' | 'USD') =>
  new Intl.NumberFormat(currency === 'USD' ? 'en-US' : 'en-NG', {
    style: 'currency', currency, minimumFractionDigits: 0, maximumFractionDigits: 0,
  }).format(Math.round(cents / 100))

const withVat = (cents: number) => Math.round(cents * 1.075)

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
    {currency === 'NGN' ? <p className="text-xs text-black/55 mb-3">+ 7.5% VAT · checkout total {money(monthlyGross, currency)}/month equivalent</p> : <p className="text-xs text-black/55 mb-3">International USD pricing · strategic market price</p>}
    {yearly && <p className="text-xs text-[var(--av-success)] mb-3">Billed yearly · {money(annual, currency)}{currency === 'NGN' ? ' + VAT' : ''}</p>}
    {tier.is_founding_price && tier.founding_label && <div className="flex gap-1.5 items-center mb-4 text-xs text-[var(--av-primary)]"><Lock size={11}/> {tier.founding_label} — price locked while subscribed</div>}
    <ul className="space-y-2 mb-6">{tier.features.map((f, i) => <li key={i} className="flex gap-2 text-sm text-black/65"><Check size={14} className="mt-0.5 text-[var(--av-success)] shrink-0"/>{f}</li>)}</ul>
    <button onClick={go} className={`w-full min-h-11 py-2.5 rounded-lg text-sm font-medium ${tier.is_popular ? 'bg-[var(--av-primary)] text-white' : 'bg-[#F8F9FA] text-black border border-black/10'}`}>Continue to checkout <ArrowRight size={15} className="inline ml-1"/></button>
  </div>
}

export default function Pricing() {
  const [params, setParams] = useSearchParams()
  const [tiers, setTiers] = useState<PricingTier[]>([])
  const [loading, setLoading] = useState(true)
  const [yearly, setYearly] = useState(true)
  const [open, setOpen] = useState<number | null>(null)
  const currency: 'NGN' | 'USD' = params.get('currency') === 'USD' ? 'USD' : 'NGN'

  useEffect(() => {
    captureAttribution(); trackPageView(); trackViewContent('pricing')
    let active = true
    supabase.rpc('get_pricing_tiers').then(({ data, error }) => {
      if (!active) return
      if (!error && Array.isArray(data)) setTiers(data as PricingTier[])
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
  return <div className="min-h-screen bg-white">
    <section className="pt-24 pb-14 px-4 bg-[#F8F9FA]"><div className="max-w-5xl mx-auto text-center"><Link to="/" className="inline-flex items-center min-h-11 px-2 -mx-2 text-2xl font-semibold text-black">Avenize</Link><h1 className="text-4xl sm:text-5xl font-bold text-black mt-8 mb-4">Simple, honest pricing</h1><p className="text-lg text-black/60 mb-7">One connected Business OS, priced around the capacity and complexity of your business.</p><div className="inline-flex rounded-full p-1 bg-white border border-black/10 mb-4"><button onClick={() => setCurrency('NGN')} className={`px-5 min-h-11 rounded-full text-sm ${currency === 'NGN' ? 'bg-[var(--av-primary)] text-white' : 'text-black/60'}`}>Nigeria · NGN</button><button onClick={() => setCurrency('USD')} className={`px-5 min-h-11 rounded-full text-sm ${currency === 'USD' ? 'bg-[var(--av-primary)] text-white' : 'text-black/60'}`}>International · USD</button></div><div><span className="inline-flex rounded-full p-1 bg-white border border-black/10"><button onClick={() => setYearly(false)} className={`px-5 min-h-11 rounded-full text-sm ${!yearly ? 'bg-[var(--av-primary)] text-white' : 'text-black/60'}`}>Monthly</button><button onClick={() => setYearly(true)} className={`px-5 min-h-11 rounded-full text-sm ${yearly ? 'bg-[var(--av-primary)] text-white' : 'text-black/60'}`}>Yearly · save ~17%</button></span></div></div></section>
    <section className="py-16 px-4"><div className="max-w-6xl mx-auto grid sm:grid-cols-2 lg:grid-cols-5 gap-4">{loading ? Array.from({length:5},(_,i)=><div key={i} className="h-[390px] rounded-2xl bg-[#F8F9FA] animate-pulse"/>) : tiers.map(t => <Card key={t.plan_code} tier={t} yearly={yearly} currency={currency}/>)}</div></section>
    <section className="py-16 px-4 bg-[#F8F9FA]"><div className="max-w-3xl mx-auto"><h2 className="text-3xl font-bold text-black mb-8 text-center">Questions</h2>{faqs.map(([q,a], i) => <div key={q} className="mb-3 rounded-xl bg-white p-5"><button onClick={() => setOpen(open === i ? null : i)} className="w-full min-h-11 flex justify-between items-center gap-3 text-left font-medium text-black"><span>{q}</span><ChevronDown size={20} className={open === i ? 'rotate-180' : ''}/></button>{open === i && <p className="mt-4 text-sm text-black/60">{a}</p>}</div>)}</div></section>
  </div>
}
