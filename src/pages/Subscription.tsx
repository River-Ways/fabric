import { formatDate as formatDateLocale, formatCurrency as formatCurrencyLocale } from '../lib/format'
import { useEffect, useState } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import { supabase } from '../lib/supabase'
import { ArrowUpCircle, Calendar, Check, ChevronRight, Clock, CreditCard, Download, Loader2, RefreshCw, Users, X } from 'lucide-react'
import { useSubscriptionData } from '../lib/useSubscriptionData'
import { useAuth } from '../lib/AuthContext'
import { startPlanCheckout, verifyPaymentReturn, type PaymentVerdict } from '../lib/payments'
import { trackEvent } from '../lib/analytics'

const PAYSTACK_TEST_PAYMENT_URL = 'https://paystack.shop/pay/testavenzie'

const STATUS_CONFIG: Record<string, { label: string; className: string }> = {
  active: { label: 'Active', className: 'text-[var(--av-success)] bg-[var(--av-success-soft)]' }, trialing: { label: 'Trial', className: 'text-[var(--av-primary)] bg-[var(--av-primary-soft)]' }, cancelled: { label: 'Cancelled', className: 'text-[var(--av-danger)] bg-[var(--av-danger-soft)]' }, expired: { label: 'Expired', className: 'text-[var(--av-danger)] bg-[var(--av-danger-soft)]' }, past_due: { label: 'Past Due', className: 'text-[var(--av-warning)] bg-amber-100' }, paused: { label: 'Paused', className: 'text-[var(--av-text-muted)] bg-[var(--av-surface-2)]' }, successful: { label: 'Paid', className: 'text-[var(--av-success)] bg-[var(--av-success-soft)]' }, pending: { label: 'Pending', className: 'text-[var(--av-warning)] bg-amber-100' }, failed: { label: 'Failed', className: 'text-[var(--av-danger)] bg-[var(--av-danger-soft)]' }, refunded: { label: 'Refunded', className: 'text-[var(--av-text)] bg-[var(--av-surface-2)]' }, paid: { label: 'Paid', className: 'text-[var(--av-success)] bg-[var(--av-success-soft)]' }, void: { label: 'Void', className: 'text-[var(--av-text-muted)] bg-[var(--av-surface-2)]' },
}

export default function Subscription() {
  const { staff } = useAuth()
  const { subscription, payments, invoices, availablePlans, loading, error, refresh, cancelSubscription } = useSubscriptionData()
  const [billingCycle, setBillingCycle] = useState<'monthly' | 'yearly'>('yearly')
  const [showCancelModal, setShowCancelModal] = useState(false)
  const [cancelling, setCancelling] = useState(false)
  const [cancelMessage, setCancelMessage] = useState('')
  const [processingPlan, setProcessingPlan] = useState<string | null>(null)
  const [params, setParams] = useSearchParams()
  const [paymentVerdict, setPaymentVerdict] = useState<PaymentVerdict | null>(null)
  const [paymentReturnError, setPaymentReturnError] = useState<string | null>(null)
  const [retryingPayment, setRetryingPayment] = useState(false)
  const [reconcilingPayments, setReconcilingPayments] = useState(false)
  const [reconcileMessage, setReconcileMessage] = useState('')
  const [testReference, setTestReference] = useState('')
  const [testVerification, setTestVerification] = useState<string | null>(null)
  const [verifyingTestPayment, setVerifyingTestPayment] = useState(false)

  useEffect(() => {
    const reference = params.get('reference') || params.get('trxref')
    const provider = params.get('provider') === 'paddle' ? 'paddle' : 'paystack'
    if (!reference) return
    let cancelled = false
    const check = async () => {
      setPaymentReturnError(null)
      const verdict = await verifyPaymentReturn(reference, provider)
      if (cancelled) return
      setPaymentVerdict(verdict)
      if (!verdict) {
        setPaymentReturnError('Avenize could not verify this payment reference yet. The payment may have returned from a provider page outside the Avenize checkout, or the provider has not finished settling it. We have kept the reference so you can retry without losing the payment trail.')
        void trackEvent('payment_return_verification_error', { reference, provider }, { businessId: staff?.business_id, staffId: staff?.id, immediate: true })
        return
      }
      void trackEvent('payment_returned', { reference, provider, providerStatus: verdict.providerStatus ?? null, status: verdict.status ?? null, plan: verdict.planCode ?? null, billingCycle: verdict.billingCycle ?? null }, { businessId: staff?.business_id, staffId: staff?.id, immediate: true })
      if (verdict.providerStatus === 'abandoned') void trackEvent('payment_abandoned', { reference, plan: verdict.planCode, billingCycle: verdict.billingCycle, amountCents: verdict.amountCents, currency: verdict.currency }, { businessId: staff?.business_id, staffId: staff?.id, immediate: true })
      else if (verdict.providerStatus && /fraud/i.test(verdict.providerStatus)) void trackEvent('payment_fraud_rejected', { reference, plan: verdict.planCode, billingCycle: verdict.billingCycle, amountCents: verdict.amountCents, currency: verdict.currency }, { businessId: staff?.business_id, staffId: staff?.id, immediate: true })
      else if (verdict.status === 'failed') void trackEvent('payment_failed', { reference, providerStatus: verdict.providerStatus, plan: verdict.planCode, billingCycle: verdict.billingCycle, amountCents: verdict.amountCents, currency: verdict.currency }, { businessId: staff?.business_id, staffId: staff?.id, immediate: true })
      params.delete('reference')
      params.delete('trxref')
      params.delete('provider')
      params.delete('nativeReturn')
      setParams(params, { replace: true })
      void refresh()
      // Retry once when the payment has not settled OR the server has not yet
      // confirmed the entitlement. A settled payment with no paid entitlement is
      // not an active plan, so it must not stop the retry either.
      if (verdict.status !== 'success' || verdict.conversion?.eligible !== true) setTimeout(async () => { if (cancelled) return; const later = await verifyPaymentReturn(reference, provider); if (!cancelled && later) setPaymentVerdict(later); void refresh() }, 4000)
    }
    void check()
    return () => { cancelled = true }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  const isAdmin = staff?.role === 'owner' || staff?.role === 'admin'
  const formatDate = (value: string | null) => value ? formatDateLocale(value, { year: 'numeric', month: 'long', day: 'numeric' }) : '—'
  const formatCurrency = (amount: number, currency = 'NGN') => formatCurrencyLocale(amount, currency)
  const startUpgrade = (planCode: string) => { setProcessingPlan(planCode); void trackEvent('payment_checkout_selected', { plan: planCode, billingCycle, currency: 'NGN' }, { businessId: staff?.business_id, staffId: staff?.id }); window.location.href = `/upgrade?plan=${encodeURIComponent(planCode)}&billing=${billingCycle}` }
  const reconcilePayments = async () => {
    setReconcilingPayments(true); setReconcileMessage('')
    try {
      const { data, error } = await supabase.functions.invoke('paystack-reconcile', { body: {} })
      if (error) throw error
      const results = Array.isArray(data?.results) ? data.results : []
      const recovered = results.filter((r: any) => r.status === 'success').length
      const failed = results.filter((r: any) => r.status === 'failed').length
      const pending = results.filter((r: any) => r.status === 'unchanged').length
      setReconcileMessage(`Checked ${data?.checked ?? 0} payment attempts: ${recovered} recovered, ${failed} closed as failed, ${pending} still pending.`)
      await refresh()
    } catch (error) {
      setReconcileMessage(error instanceof Error ? error.message : 'Payment reconciliation failed.')
    } finally { setReconcilingPayments(false) }
  }
  const verifyTestPayment = async () => {
    const reference = testReference.trim()
    if (!reference) return
    setVerifyingTestPayment(true); setTestVerification(null)
    try {
      const { data, error } = await supabase.functions.invoke('paystack-reconcile', { body: { testReference: reference } })
      if (error) throw error
      setTestVerification(data?.status === 'success'
        ? `Verified: ${data.amount ? formatCurrency(Number(data.amount) / 100, data.currency || 'NGN') : 'payment'} received successfully. This test payment does not activate a subscription.`
        : `Paystack reports this reference as ${data?.providerStatus || 'not successful'}. No subscription was changed.`)
    } catch (error) {
      setTestVerification(error instanceof Error ? error.message : 'Could not verify the test payment.')
    } finally { setVerifyingTestPayment(false) }
  }
  const handleCancel = async () => { setCancelling(true); const result = await cancelSubscription(true); setCancelMessage(result.message); setTimeout(() => { setShowCancelModal(false); setCancelMessage(''); setCancelling(false) }, 2000) }

  if (loading) return <div className="flex items-center justify-center py-20"><Loader2 className="w-8 h-8 animate-spin text-[var(--av-primary)]" /></div>
  return <div className="av-redesign-payment pb-20 space-y-5">
    <div className="flex flex-wrap items-center justify-between gap-4"><div className="flex items-center gap-3"><div className="w-11 h-11 rounded-2xl bg-[var(--av-primary-soft)] border border-[var(--av-border)] flex items-center justify-center"><CreditCard className="w-5 h-5 text-[var(--av-primary)]" /></div><div><h1 className="text-2xl font-bold">Subscription & Billing</h1><p className="text-sm text-[var(--av-text-muted)]">Manage your plan and payment history</p></div></div><div className="flex items-center gap-2"><button onClick={refresh} className="p-2 rounded-lg hover:bg-[var(--av-surface-3)]" title="Refresh"><RefreshCw className="w-5 h-5" /></button>{isAdmin && <button onClick={reconcilePayments} disabled={reconcilingPayments} className="av-redesign-payment__secondary border border-[var(--av-border)] px-4 text-xs disabled:opacity-50" title="Check Paystack for payments that have not settled in Avenize"><RefreshCw className={`w-4 h-4 ${reconcilingPayments ? 'animate-spin' : ''}`} />{reconcilingPayments ? 'Checking payments…' : 'Check payment status'}</button>}</div></div>
    {error && <div className="rounded-xl bg-[var(--av-danger-soft)] p-4 text-sm text-[var(--av-danger)]">{error}</div>}{reconcileMessage && <div className="rounded-xl bg-[var(--av-primary-soft)] p-4 text-sm text-[var(--av-text)]">{reconcileMessage}</div>}
    {isAdmin && <section className="rounded-2xl border border-[var(--av-border-strong)]/[0.08] bg-[var(--av-surface-elevated)] p-6"><div className="flex items-start justify-between gap-4"><div><h2 className="text-lg font-semibold">Payment test</h2><p className="text-sm text-[var(--av-text-muted)] mt-1">Run a controlled ₦100 Paystack payment without changing your subscription.</p></div><span className="text-xs font-medium px-2.5 py-1 rounded-full bg-[var(--av-warning-soft)] text-[var(--av-warning)]">Admin test</span></div><div className="mt-5 flex flex-col sm:flex-row gap-3"><a href={PAYSTACK_TEST_PAYMENT_URL} target="_blank" rel="noopener noreferrer" className="av-redesign-payment__primary inline-flex items-center justify-center bg-[var(--av-primary)] text-white px-4 text-sm">Open ₦100 Paystack test payment</a></div><div className="mt-5 grid gap-3 sm:grid-cols-[1fr_auto]"><input value={testReference} onChange={(e) => setTestReference(e.target.value)} placeholder="Paste Paystack reference after payment" className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-4 py-3 text-sm" aria-label="Paystack test payment reference" /><button onClick={verifyTestPayment} disabled={!testReference.trim() || verifyingTestPayment} className="av-redesign-payment__secondary border border-[var(--av-border)] px-4 text-sm disabled:opacity-50">{verifyingTestPayment ? 'Verifying…' : 'Verify test payment'}</button></div>{testVerification && <p className="mt-3 rounded-xl bg-[var(--av-primary-soft)] p-3 text-sm">{testVerification}</p>}<p className="mt-3 text-xs text-[var(--av-text-muted)]">This external test link is intentionally isolated from subscription activation. A successful test proves the provider can complete a real charge; it does not grant plan access.</p></section>}
    {paymentReturnError && <div className="rounded-xl bg-[var(--av-warning-soft)] p-4 flex items-center gap-3 text-sm"><Clock className="w-5 h-5 shrink-0 text-[var(--av-warning)]" /><div className="flex-1"><p>{paymentReturnError}</p><button onClick={() => { setPaymentReturnError(null); const reference = params.get('reference') || params.get('trxref'); const provider = params.get('provider') === 'paddle' ? 'paddle' : 'paystack'; if (reference) void verifyPaymentReturn(reference, provider).then((v) => { if (v) { setPaymentVerdict(v); setPaymentReturnError(null); void refresh() } else setPaymentReturnError('The payment is still not verifiable by Avenize. Please wait a moment and try again.') }) }} className="mt-2 font-semibold underline">Retry verification</button></div></div>}
    {paymentVerdict && <div className={`rounded-xl p-4 flex items-center gap-3 ${paymentVerdict.status === 'success' ? 'bg-[var(--av-success-soft)]' : paymentVerdict.status === 'failed' ? 'bg-[var(--av-danger-soft)]' : 'bg-[var(--av-primary-soft)]'}`}>{(paymentVerdict.status === 'success' && paymentVerdict.conversion?.eligible === true) ? <Check className="w-5 h-5 text-[var(--av-success)]" /> : paymentVerdict.status === 'failed' ? <X className="w-5 h-5 text-[var(--av-danger)]" /> : <Loader2 className="w-5 h-5 animate-spin text-[var(--av-primary)]" />}<div className="flex-1"><p className="text-sm">{paymentVerdict.status === 'success' ? (paymentVerdict.conversion?.eligible === true ? 'Payment verified. Your plan is now active.' : 'Payment received. We are finalising your plan — this page updates automatically.') : paymentVerdict.providerStatus === 'abandoned' ? 'This payment was left incomplete. Your plan has not changed — you can safely try again.' : /fraud/i.test(paymentVerdict.providerStatus || '') ? 'Paystack declined this transaction during its fraud screening. Your plan has not changed.' : paymentVerdict.status === 'failed' ? 'Payment was not completed. Your plan has not changed.' : 'Confirming your payment with Paystack…'}</p>{paymentVerdict.status === 'failed' && <div className="mt-3 flex flex-col sm:flex-row gap-2"><button disabled={retryingPayment} onClick={async () => { if (!paymentVerdict.planCode || !paymentVerdict.billingCycle) return; setRetryingPayment(true); try { const checkout = await startPlanCheckout(paymentVerdict.planCode, paymentVerdict.billingCycle, paymentVerdict.currency === 'USD' ? 'USD' : 'NGN'); window.location.assign(checkout.authorizationUrl || '/upgrade') } catch (error) { window.dispatchEvent(new CustomEvent('avenize:sarah-open', { detail: { message: `My Avenize payment failed for the ${paymentVerdict.planCode} plan. Please help me retry it. Error: ${error instanceof Error ? error.message : 'unknown payment error'}` } })) } finally { setRetryingPayment(false) } }} className="av-redesign-payment__secondary px-4 text-white bg-[var(--av-primary)] disabled:opacity-50">{retryingPayment ? 'Opening payment…' : 'Try payment again'}</button><button onClick={() => window.dispatchEvent(new CustomEvent('avenize:sarah-open', { detail: { message: `I need help completing my Avenize ${paymentVerdict.planCode || ''} payment. The last attempt was not completed.` } }))} className="rounded-lg px-3 py-2 text-xs font-medium border border-[var(--av-border)]">Get payment help</button></div>}</div><button className="av-redesign-payment__secondary ml-auto px-3 text-xs text-[var(--av-text-muted)]" onClick={() => setPaymentVerdict(null)}>Dismiss</button></div>}

    <section className="rounded-2xl border border-[var(--av-border-strong)]/[0.08] bg-[var(--av-surface-elevated)] p-6"><div className="flex items-center justify-between gap-4 mb-5"><h2 className="text-lg font-semibold">Current Plan</h2>{subscription?.status && <span className={`px-3 py-1 rounded-full text-xs font-medium ${STATUS_CONFIG[subscription.status]?.className || 'bg-[var(--av-surface-2)]'}`}>{STATUS_CONFIG[subscription.status]?.label || subscription.status}</span>}</div>{subscription ? <div className="space-y-5"><div className="flex flex-wrap items-baseline gap-3"><span className="text-3xl font-bold">{subscription.plan_name || 'Free'}</span><span className="text-lg text-[var(--av-text-muted)]">{formatCurrency(subscription.amount, subscription.currency)}/{subscription.billing_cycle === 'yearly' ? 'year' : 'month'}</span></div><div className="grid sm:grid-cols-3 gap-4 border-t border-[var(--av-border-strong)]/[0.06] pt-5"><div className="flex flex-col sm:flex-row gap-3"><Calendar className="w-5 h-5 text-[var(--av-text-muted)]" /><div><p className="text-xs text-[var(--av-text-muted)]">Start Date</p><p className="text-sm font-medium">{formatDate(subscription.start_date)}</p></div></div><div className="flex gap-3"><Clock className="w-5 h-5 text-[var(--av-text-muted)]" /><div><p className="text-xs text-[var(--av-text-muted)]">Next Billing</p><p className="text-sm font-medium">{formatDate(subscription.next_billing_date)}</p></div></div><div className="flex gap-3"><Users className="w-5 h-5 text-[var(--av-text-muted)]" /><div><p className="text-xs text-[var(--av-text-muted)]">Seats</p><p className="text-sm font-medium">{subscription.seats_included}</p></div></div></div>{isAdmin && subscription.status === 'active' && <button onClick={() => setShowCancelModal(true)} className="text-sm text-[var(--av-danger)]">Cancel subscription</button>}</div> : <div className="py-6 text-center"><h3 className="font-semibold text-lg">Free Plan</h3><p className="text-sm text-[var(--av-text-muted)] mt-1 mb-4">Upgrade to unlock the full Avenize operating system.</p><Link to="/upgrade" className="inline-flex items-center gap-2 px-5 py-2.5 rounded-xl bg-[var(--av-primary)] text-white font-medium"><ArrowUpCircle className="w-4 h-4" /> Upgrade Now</Link></div>}</section>

    {(!subscription || subscription.plan === 'free') && availablePlans.length > 0 && <section className="rounded-2xl border border-[var(--av-border-strong)]/[0.08] bg-[var(--av-surface-elevated)] p-6"><div className="flex flex-wrap items-center justify-between gap-4 mb-5"><h2 className="text-lg font-semibold">Available Plans</h2><div className="flex rounded-xl bg-[var(--av-surface-2)] p-1"><button onClick={() => setBillingCycle('monthly')} className={`px-4 py-2 rounded-lg text-sm ${billingCycle === 'monthly' ? 'bg-[var(--av-surface)] shadow-sm font-medium' : ''}`}>Monthly</button><button onClick={() => setBillingCycle('yearly')} className={`px-4 py-2 rounded-lg text-sm ${billingCycle === 'yearly' ? 'bg-[var(--av-surface)] shadow-sm font-medium' : ''}`}>Yearly</button></div></div><div className="grid md:grid-cols-2 lg:grid-cols-3 gap-4">{availablePlans.map((plan) => <div key={plan.code} className="rounded-xl border border-[var(--av-border-strong)]/[0.08] p-4"><h3 className="font-semibold">{plan.name}</h3><div className="mt-2 mb-4"><span className="text-2xl font-bold">{formatCurrency(billingCycle === 'monthly' ? plan.monthly_price : plan.yearly_monthly_equivalent)}</span><span className="text-sm text-[var(--av-text-muted)]">/mo</span></div><button onClick={() => startUpgrade(plan.code)} disabled={processingPlan === plan.code} className="av-redesign-payment__primary w-full bg-[var(--av-primary)] text-white px-4 text-sm disabled:opacity-50">{processingPlan === plan.code ? <Loader2 className="w-4 h-4 animate-spin mx-auto" /> : 'Subscribe'}</button></div>)}</div></section>}

    {payments.length > 0 && <section className="rounded-2xl border border-[var(--av-border-strong)]/[0.08] bg-[var(--av-surface-elevated)] overflow-hidden"><div className="p-6 border-b border-[var(--av-border-strong)]/[0.06] flex justify-between"><h2 className="font-semibold text-lg">Payment History</h2><span className="text-sm text-[var(--av-text-muted)]">{payments.length} transactions</span></div>{payments.slice(0, 10).map((payment) => <div key={payment.id} className="p-4 flex items-center justify-between gap-4 border-b border-[var(--av-border-strong)]/[0.05] last:border-0"><div className="flex items-center gap-3"><div className="w-9 h-9 rounded-full bg-[var(--av-success-soft)] flex items-center justify-center"><Check className="w-4 h-4 text-[var(--av-success)]" /></div><div><p className="font-medium text-sm">{payment.description}</p><p className="text-xs text-[var(--av-text-muted)]">{formatDate(payment.paid_at)}</p></div></div><div className="text-right"><p className="font-medium text-sm">{formatCurrency(payment.amount, payment.currency)}</p><span className={`text-xs px-2 py-0.5 rounded ${STATUS_CONFIG[payment.status]?.className || 'bg-[var(--av-surface-2)]'}`}>{STATUS_CONFIG[payment.status]?.label || payment.status}</span></div></div>)}</section>}

    {invoices.length > 0 && <section className="rounded-2xl border border-[var(--av-border-strong)]/[0.08] bg-[var(--av-surface-elevated)] overflow-hidden"><div className="p-6 border-b border-[var(--av-border-strong)]/[0.06]"><h2 className="font-semibold text-lg">Invoices</h2></div>{invoices.map((invoice) => <div key={invoice.id} className="p-4 flex items-center justify-between gap-4 border-b border-[var(--av-border-strong)]/[0.05] last:border-0"><div><p className="font-medium">{invoice.invoice_number}</p><p className="text-xs text-[var(--av-text-muted)]">Due {formatDate(invoice.due_date)}</p></div><div className="flex items-center gap-3"><span className="font-medium">{formatCurrency(invoice.amount, invoice.currency)}</span>{invoice.pdf_url && <a href={invoice.pdf_url} target="_blank" rel="noopener noreferrer" title="Download invoice"><Download className="w-5 h-5" /></a>}<ChevronRight className="w-4 h-4 text-[var(--av-text-muted)]" /></div></div>)}</section>}

    <Link to="/app/payments" className="rounded-2xl border border-[var(--av-border-strong)]/[0.08] bg-[var(--av-surface-elevated)] p-4 flex items-center justify-between"><div><p className="font-medium">Payment Methods</p><p className="text-sm text-[var(--av-text-muted)]">Manage your saved payment methods</p></div><ChevronRight className="w-5 h-5" /></Link>

    {showCancelModal && <div className="fixed inset-0 z-50 bg-black/50 flex items-center justify-center p-4"><div className="w-full max-w-md rounded-2xl bg-[var(--av-surface-elevated)] shadow-2xl p-6"><h2 className="text-lg font-bold">Cancel Subscription</h2>{cancelMessage ? <div className="py-8 text-center"><Check className="w-10 h-10 mx-auto text-[var(--av-success)] mb-3" /><p>{cancelMessage}</p></div> : <><p className="text-sm text-[var(--av-text-muted)] my-5">Your access will remain active through the paid period.</p><div className="flex gap-3"><button onClick={() => setShowCancelModal(false)} className="av-redesign-payment__secondary flex-1 rounded-xl border py-3 px-4">Keep Subscription</button><button onClick={handleCancel} disabled={cancelling} className="av-redesign-payment__secondary flex-1 rounded-xl bg-[var(--av-danger)] text-white py-3 px-4 disabled:opacity-50">{cancelling ? 'Cancelling…' : 'Cancel Subscription'}</button></div></>}</div></div>}
  </div>
}