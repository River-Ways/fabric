/**
 * EntitlementGate Component
 * Wraps features that require specific plan/feature entitlements.
 */

import type { ReactNode } from 'react'
import { Crown, Lock } from 'lucide-react'
import { useNavigate } from 'react-router-dom'
import { Button } from '@/components/ui/button'
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog'
import { Card, CardContent } from '@/components/ui/card'
import { useEntitlement, FeatureKey, FEATURES } from '../lib/useEntitlement'
import { useAuth } from '../lib/AuthContext'
import { hasBillingManagementAccess } from '../lib/billingAccess'

interface EntitlementGateProps {
  feature: FeatureKey
  children: ReactNode
  fallback?: ReactNode
  showUpgradePrompt?: boolean
  modal?: boolean
}

export default function EntitlementGate({ feature, children, fallback, showUpgradePrompt = true, modal = false }: EntitlementGateProps) {
  const { hasAccess, loading, plan } = useEntitlement(feature)
  const { staff } = useAuth()
  const canManageBilling = hasBillingManagementAccess(staff?.role)
  const navigate = useNavigate()
  const featureInfo = FEATURES[feature]

  if (loading) return null
  if (hasAccess) return <>{children}</>
  if (fallback) return <>{fallback}</>
  if (!showUpgradePrompt) return null

  const prompt = (
    <Card className={modal ? 'w-full max-w-md border-[var(--av-border)]' : ''}>
      <CardContent className="flex flex-col items-center justify-center p-6 text-center">
        <div className="mb-4 flex h-12 w-12 items-center justify-center rounded-full bg-[var(--av-warning-soft)]">
          <Lock className="h-5 w-5 text-[var(--av-warning)]" aria-hidden="true" />
        </div>
        <h3 className="mb-2 text-lg font-semibold text-[var(--av-text)]">
          {featureInfo?.label ?? 'This feature'} requires a higher plan
        </h3>
        <p className="mb-6 max-w-xs text-sm text-[var(--av-text-secondary)]">
          Your current {plan} plan does not include this feature. Upgrade to unlock it.
        </p>
        <div className="flex flex-wrap justify-center gap-3">
          <Button variant="outline" onClick={() => navigate('/app/settings')}>Maybe Later</Button>
          {canManageBilling ? (
            <Button onClick={() => navigate('/app/subscription')}>
              <Crown className="h-4 w-4" aria-hidden="true" />
              Upgrade Plan
            </Button>
          ) : (
            <p className="text-xs text-[var(--av-text-muted)]">Ask your workspace owner or admin to upgrade this workspace.</p>
          )}
        </div>
      </CardContent>
    </Card>
  )

  if (modal) {
    return (
      <Dialog open onOpenChange={(open) => { if (!open) navigate('/app/settings') }}>
        <DialogContent className="max-w-md">
          <DialogHeader>
            <DialogTitle>Upgrade required</DialogTitle>
            <DialogDescription>{featureInfo?.label ?? 'This feature'} is available on a higher plan.</DialogDescription>
          </DialogHeader>
          {prompt}
          <DialogFooter />
        </DialogContent>
      </Dialog>
    )
  }

  return prompt
}

interface UpgradeBadgeProps {
  plan: string
  children: ReactNode
}

export function UpgradeBadge({ plan, children }: UpgradeBadgeProps) {
  return (
    <span className="group relative inline-flex">
      {children}
      <span role="tooltip" className="pointer-events-none absolute -top-10 left-1/2 z-20 -translate-x-1/2 whitespace-nowrap rounded-md bg-[var(--av-text)] px-2 py-1 text-xs text-white opacity-0 shadow-sm transition-opacity group-hover:opacity-100 group-focus-within:opacity-100">
        Requires {plan} plan
      </span>
    </span>
  )
}

interface FeatureBannerProps {
  feature: FeatureKey
  requiredPlan?: string
}

export function FeatureBanner({ feature, requiredPlan }: FeatureBannerProps) {
  const { hasAccess } = useEntitlement(feature)
  const { staff } = useAuth()
  const canManageBilling = staff?.role === 'owner' || staff?.role === 'admin'
  const navigate = useNavigate()
  if (hasAccess) return null

  const planLabel = requiredPlan || 'Professional'
  return (
    <div className="border-b border-[var(--av-warning)]/30 bg-[var(--av-warning-soft)] p-4">
      <div className="mx-auto flex max-w-6xl items-center justify-between gap-4">
        <div className="flex min-w-0 items-center gap-3">
          <Lock className="h-4 w-4 shrink-0 text-[var(--av-warning)]" aria-hidden="true" />
          <span className="text-sm text-[var(--av-text)]">
            <strong>{FEATURES[feature]?.label}</strong> is available on {planLabel}+ plans
          </span>
        </div>
        {canManageBilling ? (
          <Button variant="link" size="sm" onClick={() => navigate('/app/subscription')}>
            <Crown className="h-3.5 w-3.5" aria-hidden="true" />
            Upgrade
          </Button>
        ) : (
          <span className="text-xs text-[var(--av-text-muted)]">Ask your workspace owner to upgrade</span>
        )}
      </div>
    </div>
  )
}
