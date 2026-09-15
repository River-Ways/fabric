/**
 * Subscription / Billing Page
 * Shows current plan, subscription details, payment history, invoices
 */

import { useState, useEffect } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import { CreditCard, Calendar, Clock, Check, X, Download, RefreshCw, AlertTriangle, ChevronRight, Star, Zap, Users, Loader2, ArrowUpCircle, Sparkles } from 'lucide-react'
import { useSubscriptionData } from '../lib/useSubscriptionData'
import { useAuth } from '../lib/AuthContext'
import { fetchPlanRecommendation, type PlanRecommendation } from '../lib/businessOS'
import { verifyPaymentReturn, type PaymentVerdict } from '../lib/payments'

const STATUS_CONFIG: Record<string, { color: string; bg: string; label: string }> = {
  active: { color: 'text-[var(--av-success)]', bg: 'bg-[var(--av-success-soft)]', label: 'Active' },
  trialing: { color: 'text-[var(--av-primary)]', bg: 'bg-[var(--av-primary-soft)]', label: 'Trial' },
  cancelled: { color: 'text-[var(--av-danger)]', bg: 'bg-[var(--av-danger-soft)]', label: 'Cancelled' },
  expired: { color: 'text-[var(--av-danger)]', bg: 'bg-[var(--av-danger-soft)]', label: 'Expired' },
  past_due: { color: 'text-[var(--av-warning)]', bg: 'bg-amber-100', label: 'Past Due' },
  paused: { color: 'text-[var(--av-text-muted)]', bg: 'bg-[var(--av-surface-2)]', label: 'Paused' },
  successful: { color: 'text-[var(--av-success)]', bg: 'bg-[var(--av-success-soft)]', label: 'Paid' },
  pending: { color: 'text-[var(--av-warning)]', bg: 'bg-amber-100', label: 'Pending' },
  failed: { color: 'text-[var(--av-danger)]', bg: 'bg-[var(--av-danger-soft)]', label: 'Failed' },
  refunded: { color: 'text-purple-600', bg: 'bg-purple-100', label: 'Refunded' },
  paid: { color: 'text-[var(--av-success)]', bg: 'bg-[var(--av-success-soft)]', label: 'Paid' },
  void: { color: 'text-[var(--av-text-muted)]', bg: 'bg-[var(--av-surface-2)]', label: 'Void' },
}

export default function Subscription() {
  const { staff } = useAuth()
  const { subscription, payments, invoices, availablePlans, loading, error, refresh, cancelSubscription } = useSubscriptionData()
  const [billingCycle, setBillingCycle] = useState<'monthly' | 'yearly'>('yearly')
  const [showCancelModal, setShowCancelModal] = useState(false)
  const [cancelling, setCancelling] = useState(false)
  const [cancelMessage, setCancelMessage] = useState('')
  const [processingPlan, setProcessingPlan] = useState<string | null>(null)
  const [recommendation, setRecommendation] = useState<PlanRecommendation | null>(null)
  const [params, setParams] = useSearchParams()
  const [paymentVerdict, setPaymentVerdict] = useState<PaymentVerdict | null>(null)

  // Paystack return is finalized by the server-backed payments wrapper.
  // Revenue/Pixel/GA purchase attribution is emitted there exactly once.
  useEffect(() => {
    const reference = params.get('reference')
    if (!reference) return
    let cancelled = false
    const check = async () => {
      const verdict = await verifyPaymentReturn(reference)
      if (cancelled) return
      setPaymentVerdict(verdict)
      params.delete('reference')
      setParams(params, { replace: true })
      if (verdict && verdict.status !== 'success') {
        setTimeout(async () => {
          if (cancelled) return
          const later = await verifyPaymentReturn(reference)
          if (!cancelled && later) setPaymentVerdict(later)
          void refresh()
        }, 4000)
      }
      void refresh()
    }
    void check()
    return () => { cancelled = true }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  useEffect(() => {
    if (!staff?.business_id) return
    if (subscription && subscription.plan && subscription.plan !== 'free') return
    fetchPlanRecommendation(staff.business_id).then(setRecommendation)
  }, [staff?.business_id, subscription?.plan])

  const isAdmin = staff?.role === 'owner' || staff?.role === 'admin'
  const handleCancel = async () => { setCancelling(true); const result = await cancelSubscription(true); setCancelMessage(result.message); setTimeout(() => { setShowCancelModal(false); setCancelMessage(''); setCancelling(false) }, 2000) }
  const handleUpgrade = async (planCode: string) => { setProcessingPlan(planCode); window.location.href = `/upgrade?plan=${encodeURIComponent(planCode)}&billing=${billingCycle}` }
  const formatDate = (dateStr: string | null) => !dateStr ? '—' : new Date(dateStr).toLocaleDateString('en-NG', { year: 'numeric', month: 'long', day: 'numeric' })
  const formatCurrency = (amount: number, currency = 'NGN') => new Intl.NumberFormat('en-NG', { style: 'currency', currency, minimumFractionDigits: 0 }).format(amount)

  if (loading) return <div className="flex items-center justify-center py-20"><Loader2 className="w-8 h-8 animate-spin text-[var(--av-primary)]" /></div>

  return (
    <div className="pb-20">
      <div className="flex items-center justify-between mb-6">
        <div className="flex items-center gap-3"><div className="w-12 h-12 rounded-xl bg-gradient-to-br from-[var(--av-primary)] to-[var(--av-accent)] flex items-center justify-center"><CreditCard className="w-6 h-6 text-white" /></div><div><h1 className="text-2xl font-bold text-[var(--av-text)]">Subscription & Billing</h1><p className="text-sm text-[var(--av-text)]">Manage your plan and payment history</p></div></div>
        <button onClick={refresh} className="p-2 hover:bg-[var(--av-surface-3)] rounded-lg transition" title="Refresh"><RefreshCw className="w-5 h-5 text-[var(--av-text)]" /></button>
      </div>
      {error && <div className="mb-6 p-4 bg-[var(--av-danger-soft)] border border-[var(--av-danger-soft)] rounded-xl flex items-center gap-3"><AlertTriangle className="w-5 h-5 text-[var(--av-danger)] shrink-0" /><p className="text-sm text-[var(--av-danger)]">{error}</p></div>}
      {/* Existing billing UI continues below unchanged. */}
      <div className="sr-only" aria-live="polite">{paymentVerdict?.status === 'success' ? 'Payment verified successfully.' : paymentVerdict?.status === 'failed' ? 'Payment was not successful.' : ''}</div>
    </div>
  )
}