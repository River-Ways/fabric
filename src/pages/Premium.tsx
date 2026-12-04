import { formatCurrency } from '../lib/format'
import MarketingFooter from '../components/MarketingFooter'
import { getActiveLocale } from '../lib/localizationRuntime'

import { useEffect, useState } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import { ArrowLeft, CheckCircle2, CreditCard, Loader2, ShieldCheck, Zap } from 'lucide-react'
import { startPlanCheckout, type CheckoutCurrency } from '../lib/payments'
import { FALLBACK } from './Pricing'
import { trackInitiateCheckout, trackPageView } from '../lib/metaPixel'
import { trackCheckoutStarted } from '../lib/ga4'
import { useAuth } from '../lib/AuthContext'
import { hasBillingManagementAccess } from '../lib/billingAccess'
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

const formatMoney = (value: number, currency: CheckoutCurrency) => formatCurrency(value, currency)

export default function Premium() {
  const [params] = useSearchParams()
  const { session, staff } = useAuth()
  const canManageBilling = hasBillingManagementAccess(staff?.role)
  const planCode = params.get('plan') || 'starter'
  const invalidPlan = params.has('plan') && !FALLBACK.some(item => item.plan_code === planCode)
  const billing = params.get('billing') === 'yearly' ? 'yearly' : 'monthly'
  const currency: CheckoutCurrency = params.get('currency') === 'USD' ? 'USD' : 'NGN'
  // Seed from the canonical fallback so the checkout never hangs on a slow or
  // unavailable pricing fetch. The DB tier replaces it when it arrives, and the
  // fallback re-resolves if the plan in the URL changes within the SPA.
  const fallbackTier = FALLBACK.find(item => item.plan_code === planCode) ?? FALLBACK[0]
  const [dbTier, setDbTier] = useState<PricingTier | null>(null)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const tier = dbTier ?? fallbackTier ?? null
  useEffect(() => {
    trackPageView()
    let active = true
    setDbTier(null)
    supabase.rpc('get_pricing_tiers').then(({ data, error: rpcError }) => {
      if (!active || rpcError || !Array.isArray(data)) return
      const selected = (data as PricingTier[]).find(item => item.plan_code === planCode)
      if (selected) setDbTier(selected)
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
    if (!staff?.business_id) {
      setError('Choose an active workspace before starting checkout.')
      return
    }
    if (!canManageBilling) {
      setError('Only a business owner or admin can manage billing. Ask your workspace owner or admin.')
      return
    }
    setBusy(true)
    setError(null)
    try {
      const checkout = await startPlanCheckout(planCode, billing, currency, staff.business_id)
      trackInitiateCheckout(total ?? 0, currency)
      trackCheckoutStarted({ plan: planCode, billingCycle: billing, value: total ?? 0, currency })
      window.location.assign(checkout.authorizationUrl!)
    } catch (err) {
      setError(err instanceof Error ? err.message : `Could not start the secure Paystack ${currency} checkout. Please try again.`)
      setBusy(false)
    }
  }

  const provider = currency === 'USD' ? 'Paddle' : 'Paystack'

  if (!tier) return <div className="min-h-screen bg-[var(--av-surface-2)] p-6 flex items-center justify-center"><Loader2 className="animate-spin" size={22}/><span className="ml-2 text-sm text-black/60">Loading current plan pricing…</span></div>
  if (invalidPlan) return (
    <div className="min-h-screen bg-[var(--av-surface-2)] p-6 flex items-center justify-center">
      <div role="alert" className="w-full max-w-md rounded-2xl border border-[var(--av-design-line)] bg-[var(--av-design-surface)] p-6 text-center">
        <h1 className="text-xl font-bold text-[var(--av-design-text)]">That plan isn’t available</h1>
        <p className="mt-2 text-sm text-[var(--av-design-text-muted)]">Choose from the current Avenize plans to continue to secure checkout.</p>
        <Link to={`/pricing?currency=${currency}`} className="mt-5 inline-flex min-h-11 items-center justify-center rounded-xl bg-[var(--av-primary)] px-5 font-semibold text-white">View available plans</Link>
      </div>
    </div>
  )
  if (amount == null || !Number.isFinite(amount) || amount <= 0) return (
    <div className="min-h-screen bg-[var(--av-surface-2)] p-6 flex items-center justify-center">
      <div role="alert" className="w-full max-w-md rounded-2xl border border-[var(--av-design-line)] bg-[var(--av-design-surface)] p-6 text-center">
        <h1 className="text-xl font-bold text-[var(--av-design-text)]">Pricing is temporarily unavailable</h1>
        <p className="mt-2 text-sm text-[var(--av-design-text-muted)]">We couldn’t confirm a valid price for this plan and currency. Checkout is paused; no amount has been assumed.</p>
        <Link to={`/pricing?currency=${currency}`} className="mt-5 inline-flex min-h-11 items-center justify-center rounded-xl bg-[var(--av-primary)] px-5 font-semibold text-white">Return to pricing</Link>
      </div>
    </div>
  )

  return (
    <div className="av-redesign-payment min-h-screen bg-[var(--av-design-bg)]">
      <div className="mx-auto max-w-5xl px-4 py-4 sm:px-6 sm:py-8">
        <div className="flex flex-wrap items-center justify-between gap-3 mb-6"><Link to={`/pricing?currency=${currency}`} className="inline-flex items-center gap-2 text-sm text-[var(--av-design-text-muted)] hover:text-[var(--av-design-text)] min-h-10"><ArrowLeft size={16} /> Back to plans</Link><Link to={session ? "/app" : "/"} className="inline-flex items-center justify-center min-h-10 rounded-xl border border-[var(--av-design-line)] bg-[var(--av-design-surface)] px-4 text-sm font-semibold text-[var(--av-design-text)] hover:bg-[var(--av-design-surface-muted)]">Exit</Link></div>
        <div className="grid lg:grid-cols-[minmax(0,1fr)_360px] gap-5 lg:items-start">
          <section className="av-redesign-payment__surface p-5 sm:p-7 lg:p-8">
            <div className="flex items-center gap-3 mb-6"><div className="w-11 h-11 rounded-xl bg-[var(--av-primary)]/10 text-[var(--av-primary)] flex items-center justify-center"><CreditCard size={22} /></div><div><p className="text-sm text-black/50">Secure checkout</p><h1 className="text-2xl font-bold text-black">Pay with {provider}</h1></div></div>
            <div className="rounded-2xl bg-[var(--av-design-surface-muted)] border border-[var(--av-design-line)] p-5 mb-6"><p className="text-sm text-black/50 mb-1">Selected plan · {currency === 'USD' ? 'International' : 'Nigeria'}</p><div className="flex items-center justify-between"><strong className="text-xl text-black">{tier.display_name}</strong><span className="font-semibold text-black">{money(amount!)}</span></div><p className="text-sm text-black/50 mt-1">Billed {billing}</p></div>
            <div className="space-y-3 text-sm text-black/65 mb-8">
              <p className="flex gap-2"><ShieldCheck size={18} className="text-[var(--av-success)] shrink-0" /> Server-controlled {provider} checkout with the plan price resolved from Avenize's commercial catalog.</p>
              <p className="flex gap-2"><ShieldCheck size={18} className="text-[var(--av-success)] shrink-0" /> Your plan activates only after Avenize verifies the successful transaction server-side.</p>
              {currency === 'NGN' ? <p className="flex gap-2"><ShieldCheck size={18} className="text-[var(--av-success)] shrink-0" /> VAT is calculated at 7.5% and shown before you leave Avenize for payment.</p> : <p className="flex gap-2"><ShieldCheck size={18} className="text-[var(--av-success)] shrink-0" /> International USD checkout is handled by Paddle. Your subscription activates only after Avenize verifies the payment with the provider.</p>}
            </div>
            {session && staff?.business_id && !canManageBilling && <div className="rounded-xl border border-[var(--av-design-line)] bg-[var(--av-design-surface-muted)] p-4 text-sm text-[var(--av-design-text-muted)] mb-5">Only a business owner or admin can manage billing. Ask your workspace owner or admin to change the plan.</div>}
            {error && <div className="rounded-xl bg-red-50 text-red-700 p-4 text-sm mb-5">{error}</div>}
            <button onClick={startCheckout} disabled={busy || (!!session && (!staff?.business_id || !canManageBilling))} className="av-redesign-payment__primary w-full bg-[var(--av-primary)] text-white disabled:opacity-60">{busy ? <><Loader2 size={19} className="animate-spin" /> Starting secure checkout…</> : <>Pay now <Zap size={18} /></>}</button>
            <div className="av-redesign-payment__trust mt-5 text-xs text-[var(--av-design-text-muted)]"><CheckCircle2 size={14} className="text-[var(--av-success)]" /> Secure payment verification by Avenize</div>
          </section>
          <aside className="av-redesign-payment__surface p-5 sm:p-7 h-fit lg:sticky lg:top-6"><h2 className="font-bold text-lg text-black mb-5">Order summary</h2><div className="flex justify-between text-sm mb-3"><span className="text-black/60">{tier.display_name}</span><span className="text-black">{money(amount!)}</span></div>{currency === 'NGN' && <div className="flex justify-between text-sm mb-3"><span className="text-black/60">VAT (7.5%)</span><span className="text-black">{money(vat)}</span></div>}<div className="border-t border-black/5 pt-4 mt-4 flex justify-between"><strong className="text-black">Total due now</strong><strong className="text-xl text-black">{money(total!)}</strong></div><p className="text-xs text-black/45 mt-5">The checkout server remains the source of truth for the payable amount. Avenize records the transaction and activates the subscription only after successful provider verification.</p></aside>
        </div>
      </div>
      <MarketingFooter />
    </div>
  )
}
