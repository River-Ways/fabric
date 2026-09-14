/**
 * EntitlementGate Component
 * Wraps features that require specific plan/feature entitlements.
 */
import { ReactNode } from 'react'
import { useEntitlement, FeatureKey, FEATURES } from '../lib/useEntitlement'
import { Lock, Crown, X } from 'lucide-react'
import { useNavigate } from 'react-router-dom'
import { AvenizeOverlay } from './ui'

interface EntitlementGateProps { feature: FeatureKey; children: ReactNode; fallback?: ReactNode; showUpgradePrompt?: boolean; modal?: boolean }

export default function EntitlementGate({ feature, children, fallback, showUpgradePrompt = true, modal = false }: EntitlementGateProps) {
  const { hasAccess, loading, plan } = useEntitlement(feature)
  const navigate = useNavigate()
  const featureInfo = FEATURES[feature]

  if (loading) return null
  if (hasAccess) return <>{children}</>
  if (fallback) return <>{fallback}</>
  if (!showUpgradePrompt) return null

  const UpgradePrompt = () => (
    <div className={`flex flex-col items-center justify-center rounded-[var(--av-radius-md)] border-2 border-dashed p-6 text-center ${modal ? 'w-full max-w-md mx-auto' : ''}`} style={{ borderColor: 'var(--av-border-strong)', background: 'var(--av-surface)' }}>
      <div className="mb-4 flex h-12 w-12 items-center justify-center rounded-full" style={{ background: 'var(--av-warning-soft)' }}><Lock size={24} style={{ color: 'var(--av-warning)' }} /></div>
      <h3 className="mb-2 text-lg font-semibold" style={{ color: 'var(--av-text)' }}>{featureInfo?.label} requires a higher plan</h3>
      <p className="mb-6 max-w-xs text-sm" style={{ color: 'var(--av-text-secondary)' }}>Your current {plan} plan doesn't include this feature. Upgrade to unlock it.</p>
      <div className="flex gap-3">
        <button type="button" onClick={() => navigate('/app/settings')} className="min-h-[44px] rounded-[var(--av-radius-sm)] border px-4 py-2 text-sm hover:bg-[var(--av-surface-2)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]" style={{ borderColor: 'var(--av-border)', color: 'var(--av-text)' }}>Maybe Later</button>
        <button type="button" onClick={() => navigate('/app/subscription')} className="inline-flex min-h-[44px] items-center gap-2 rounded-[var(--av-radius-sm)] px-4 py-2 text-sm font-medium focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]" style={{ background: 'var(--av-primary)', color: 'var(--av-surface)' }}><Crown size={16} />Upgrade Plan</button>
      </div>
    </div>
  )

  if (modal) {
    return (
      <AvenizeOverlay open onOpenChange={open => { if (!open) navigate('/app/settings') }} kind="modal" side="center" ariaLabel={`${featureInfo?.label ?? 'Feature'} upgrade`}>
        <div className="relative w-full max-w-md p-6">
          <button type="button" onClick={() => navigate('/app/settings')} className="absolute right-3 top-3 inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-[var(--av-radius-sm)] hover:bg-[var(--av-primary-soft)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]" aria-label="Close upgrade prompt"><X size={20} style={{ color: 'var(--av-text-muted)' }} /></button>
          <UpgradePrompt />
        </div>
      </AvenizeOverlay>
    )
  }

  return <UpgradePrompt />
}

interface UpgradeBadgeProps { plan: string; children: ReactNode }
export function UpgradeBadge({ plan, children }: UpgradeBadgeProps) {
  return (
    <div className="group relative inline-block">
      {children}
      <div className="pointer-events-none absolute -top-10 left-1/2 -translate-x-1/2 whitespace-nowrap rounded-[var(--av-radius-sm)] bg-[var(--av-primary)] px-2 py-1 text-xs text-[var(--av-surface)] opacity-0 transition-opacity group-hover:opacity-100">Requires {plan} plan</div>
    </div>
  )
}

interface FeatureBannerProps { feature: FeatureKey; requiredPlan?: string }
export function FeatureBanner({ feature, requiredPlan }: FeatureBannerProps) {
  const { hasAccess } = useEntitlement(feature)
  const navigate = useNavigate()
  if (hasAccess) return null
  const planLabel = requiredPlan || 'Professional'
  return (
    <div className="border-b p-4" style={{ background: 'var(--av-warning-soft)', borderColor: 'var(--av-warning)' }}>
      <div className="mx-auto flex max-w-6xl items-center justify-between gap-3">
        <div className="flex items-center gap-3"><Lock size={18} style={{ color: 'var(--av-warning)' }} /><span className="text-sm" style={{ color: 'var(--av-text)' }}><strong>{FEATURES[feature]?.label}</strong> is available on {planLabel}+ plans</span></div>
        <button type="button" onClick={() => navigate('/app/subscription')} className="inline-flex min-h-[40px] items-center gap-1.5 text-sm font-medium hover:underline focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]" style={{ color: 'var(--av-warning)' }}><Crown size={14} />Upgrade</button>
      </div>
    </div>
  )
}
