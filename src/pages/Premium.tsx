import { getActiveLocale } from '../lib/localizationRuntime'

import { useEffect, useState } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import { ArrowLeft, CheckCircle2, CreditCard, Loader2, ShieldCheck, Zap } from 'lucide-react'
import { startPlanCheckout, type CheckoutCurrency } from '../lib/payments'
import { openPaddleCheckout } from '../lib/paddle'
import { trackInitiateCheckout, trackPageView } from '../lib/metaPixel'
import { trackCheckoutStarted } from '../lib/ga4'
import { useAuth } from '../lib/AuthContext'
import { supabase } from '../lib/supabase'

interface PricingTier {
  plan_code: string
  display_name: string
  monthly_cents: number
  yearly_cents: number
  usd_monthly_cents: number
  usd_yearly_cents: number
}

const VAT_RATE = 0.075

const formatMoney = (value: number, currency: CheckoutCurrency) => new Intl.NumberFormat(currency === 'USD' ? 'en-US' : getActiveLocale(), {
  style: 'currency', currency, minimumFractionDigits: 0, maximumFractionDigits: 0,
}).format(value)

export default function Premium() {
  const [params] = useSearchParams()
  const { session } = useAuth()
  const [tier, setTier] = useState<PricingTier | null>(null)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const planCode = params.get('plan') || 'starter'
  const billing = params.get('billing') === 'yearly' ? 'yearly' : 'monthly'
  const currency: CheckoutCurrency = params.get('currency') === 'USD' ? 'USD' : 'NGN'
  useEffect(() => {
    trackPageView()
    let active = true
    supabase.rpc('get_pricing_tiers').then(({ data, error: rpcError }) => {
      if (!active || rpcError || !Array.isArray(data)) return
      const selected = (data as PricingTier[]).find(item => item.plan_code === planCode)
      if (selected) setTier(selected)
    })
    return () => { active = false }
  }, [planCode])

  const amountCents = tier
    ? currency === 'USD'
      ? (billing === 'yearly' ? tier.usd_yearly_cents : tier.usd_monthly_cents)
      : (billing === 'yearly' ? tier.yearly_cents : tier.monthly_cents)
    : null
  const amount = amountCents == null ? null : amountCents / 100
  const vat = amount == null || currency === 'USD' ? 0 : Math.round(amount * VAT_RATE)
  const total = amount == null ? null : amount + vat
  const money = (value: number) => formatMoney(value, currency)

  const startCheckout = async () => {
    if (!session) {
      window.location.assign(`/login?redirect=${encodeURIComponent(window.location.pathname + window.location.search)}`)
      return
    }
    setBusy(true)
    setError(null)
    try {
      const checkout = await startPlanCheckout(planCode, billing, currency)
      trackInitiateCheckout(total ?? 0, currency)
      trackCheckoutStarted({ plan: planCode, billingCycle: billing, value: total ?? 0, currency })
      if (currency === 'USD') {
        await openPaddleCheckout(checkout.transactionId!)
        setBusy(false)
      } else {
        window.location.assign(checkout.authorizationUrl!)
      }
    } catch (err) {
      setError(err instanceof Error ? err.message : `Could not start the secure ${currency === 'USD' ? 'Paddle' : 'Paystack'} checkout. Please try again.`)
      setBusy(false)
    }
  }

  const provider = currency === 'USD' ? 'Paddle' : 'Paystack'

  if (!tier) return <div className="min-h-screen bg-[var(--av-surface-2)] p-6 flex items-center justify-center"><Loader2 className="animate-spin" size={22}/><span className="ml-2 text-sm text-black/60">Loading current plan pricing…</span></div>

  return (
    <div className="min-h-screen bg-[var(--av-surface-2)] p-6">
      <div className="max-w-5xl mx-auto">
        <Link to={`/pricing?currency=${currency}`} className="inline-flex items-center gap-2 text-sm text-black/60 hover:text-black mb-8"><ArrowLeft size={16} /> Back to plans</Link>
        <div className="grid lg:grid-cols-[1fr_420px] gap-6">
          <section className="bg-white rounded-2xl border border-black/5 p-8">
            <div className="flex items-center gap-3 mb-6"><div className="w-11 h-11 rounded-xl bg-[var(--av-primary)]/10 text-[var(--av-primary)] flex items-center justify-center"><CreditCard size={22} /></div><div><p className="text-sm text-black/50">Secure checkout</p><h1 className="text-2xl font-bold text-black">Pay with {provider}</h1></div></div>
            <div className="rounded-xl bg-black/[0.03] p-5 mb-6"><p className="text-sm text-black/50 mb-1">Selected plan · {currency === 'USD' ? 'International' : 'Nigeria'}</p><div className="flex items-center justify-between"><strong className="text-xl text-black">{tier.display_name}</strong><span className="font-semibold text-black">{money(amount!)}</span></div><p className="text-sm text-black/50 mt-1">Billed {billing}</p></div>
            <div className="space-y-3 text-sm text-black/65 mb-8">
              <p className="flex gap-2"><ShieldCheck size={18} className="text-[var(--av-success)] shrink-0" /> Server-controlled {provider} checkout with the plan price resolved from Avenize's commercial catalog.</p>
              <p className="flex gap-2"><ShieldCheck size={18} className="text-[var(--av-success)] shrink-0" /> Your plan activates only after Avenize verifies the successful transaction server-side.</p>
              {currency === 'NGN' ? <p className="flex gap-2"><ShieldCheck size={18} className="text-[var(--av-success)] shrink-0" /> VAT is calculated at 7.5% and shown before you leave Avenize for payment.</p> : <p className="flex gap-2"><ShieldCheck size={18} className="text-[var(--av-success)] shrink-0" /> Paddle handles international tax calculation at checkout where applicable.</p>}
            </div>
            {error && <div className="rounded-xl bg-red-50 text-red-700 p-4 text-sm mb-5">{error}</div>}
            <button onClick={startCheckout} disabled={busy} className="w-full py-3.5 rounded-xl bg-[var(--av-primary)] text-white font-semibold disabled:opacity-60 flex items-center justify-center gap-2">{busy ? <><Loader2 size={19} className="animate-spin" /> Starting secure checkout…</> : <>Continue to {provider} <Zap size={18} /></>}</button>
            <div className="mt-5 flex items-center justify-center gap-2 text-xs text-black/45"><CheckCircle2 size={14} className="text-[var(--av-success)]" /> Secure payment verification by Avenize</div>
          </section>
          <aside className="bg-white rounded-2xl border border-black/5 p-8 h-fit"><h2 className="font-bold text-lg text-black mb-5">Order summary</h2><div className="flex justify-between text-sm mb-3"><span className="text-black/60">{plan.name}</span><span className="text-black">{money(amount)}</span></div>{currency === 'NGN' && <div className="flex justify-between text-sm mb-3"><span className="text-black/60">VAT (7.5%)</span><span className="text-black">{money(vat)}</span></div>}<div className="border-t border-black/5 pt-4 mt-4 flex justify-between"><strong className="text-black">Total due now</strong><strong className="text-xl text-black">{currency === 'USD' ? 'Calculated at Paddle checkout' : money(total!)}</strong></div><p className="text-xs text-black/45 mt-5">The checkout server remains the source of truth for the payable amount. Avenize records the transaction and activates the subscription only after successful provider verification.</p></aside>
        </div>
      </div>
    </div>
  )
}
