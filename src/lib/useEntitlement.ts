/**
 * Entitlement Hook
 *
 * Compatibility adapter for legacy feature-level UI gates.
 * Server-side module authorization remains authoritative via
 * can_access_module/list_accessible_modules.
 */

import { useEffect, useState } from 'react'
import { supabase } from './supabase'
import { useAuth } from './AuthContext'
import { useActiveBusinessId, useBusiness } from './BusinessContext'
import { trackEntitlementGranted } from './ga4'

export const FEATURES = {
  time_tracking: { label: 'Time Tracking', category: 'productivity' },
  invoicing: { label: 'Invoicing & Payments', category: 'finance' },
  api_access: { label: 'API Access', category: 'integrations' },
  custom_branding: { label: 'Custom Branding', category: 'branding' },
  advanced_analytics: { label: 'Advanced Analytics', category: 'analytics' },
  unlimited_team: { label: 'Unlimited Team Members', category: 'team' },
  multi_currency: { label: 'Multi-Currency', category: 'finance' },
  automations: { label: 'Automations', category: 'productivity' },
  campaigns: { label: 'Campaigns', category: 'marketing' },
  social_media: { label: 'Social Media', category: 'marketing' },
  whatsapp: { label: 'WhatsApp', category: 'marketing' },
  sms: { label: 'SMS', category: 'marketing' },
  payments: { label: 'Payments', category: 'payments' },
  multi_bank: { label: 'Multi-Bank Transfers', category: 'payments' },
  inventory: { label: 'Inventory Management', category: 'ops' },
  projects: { label: 'Projects', category: 'ops' },
  crm: { label: 'CRM', category: 'sales' },
  support_tickets: { label: 'Support Tickets', category: 'support' },
  live_chat: { label: 'Live Chat', category: 'support' },
  knowledge_base: { label: 'Knowledge Base', category: 'ops' },
  recognition: { label: 'Team Recognition', category: 'hr' },
} as const

export type FeatureKey = keyof typeof FEATURES

/** Canonical public plans. Legacy names are aliases only and never returned. */
export const PLANS = {
  free: { label: 'Free', tier: 0 },
  starter: { label: 'Starter', tier: 1 },
  team: { label: 'Team', tier: 2 },
  business: { label: 'Business', tier: 3 },
  pro: { label: 'Pro', tier: 4 },
  scale: { label: 'Scale', tier: 5 },
} as const

export type PlanKey = keyof typeof PLANS

const PLAN_ALIASES: Record<string, PlanKey> = {
  free: 'free', Free: 'free',
  starter: 'starter', Starter: 'starter',
  team: 'team', Team: 'team',
  business: 'business', Business: 'business',
  pro: 'pro', Pro: 'pro', PRO: 'pro',
  scale: 'scale', Scale: 'scale',
  // Read-only compatibility for records not yet migrated.
  growth: 'team', Growth: 'team',
  professional: 'team', Professional: 'team',
  enterprise: 'scale', Enterprise: 'scale',
}

function normalizePlan(plan?: string): PlanKey {
  return plan ? (PLAN_ALIASES[plan] || 'free') : 'free'
}

interface BusinessEntitlement {
  id: string
  business_id: string
  plan: string
  features: Partial<Record<FeatureKey, boolean>>
  team_limit: number
  storage_limit_mb: number
  trial_ends_at: string | null
  trial_started_at: string | null
}

const FREE_FEATURES: Partial<Record<FeatureKey, boolean>> = {
  crm: true,
  projects: true,
}

const TEAM_FEATURES: Partial<Record<FeatureKey, boolean>> = {
  crm: true, projects: true, inventory: true, time_tracking: true, invoicing: true,
  payments: true, support_tickets: true, live_chat: true,
  knowledge_base: true, recognition: true,
}

const BUSINESS_FEATURES: Partial<Record<FeatureKey, boolean>> = {
  ...TEAM_FEATURES,
  multi_currency: true, campaigns: true, social_media: true, multi_bank: true,
}

const PRO_FEATURES: Partial<Record<FeatureKey, boolean>> = {
  ...BUSINESS_FEATURES,
  api_access: true, custom_branding: true, advanced_analytics: true,
  automations: true, whatsapp: true, sms: true,
}

const SCALE_FEATURES: Partial<Record<FeatureKey, boolean>> = {
  ...PRO_FEATURES,
  unlimited_team: true,
}

const PAID_FEATURES: Record<Exclude<PlanKey, 'free'>, Partial<Record<FeatureKey, boolean>>> = {
  starter: { crm: true, projects: true, inventory: true, support_tickets: true, live_chat: true },
  team: TEAM_FEATURES,
  business: BUSINESS_FEATURES,
  pro: PRO_FEATURES,
  scale: SCALE_FEATURES,
}

const ALL_TRIAL_FEATURES = Object.keys(FEATURES).reduce(
  (acc, key) => ({ ...acc, [key]: true }),
  {} as Partial<Record<FeatureKey, boolean>>,
)

function trialIsActive(entitlement: BusinessEntitlement | null): boolean {
  return entitlement?.plan === 'free' &&
    !!entitlement.trial_ends_at &&
    new Date(entitlement.trial_ends_at).getTime() > Date.now()
}

function effectiveFeatures(entitlement: BusinessEntitlement | null) {
  if (!entitlement) return FREE_FEATURES
  if (trialIsActive(entitlement)) return ALL_TRIAL_FEATURES
  const plan = normalizePlan(entitlement.plan)
  if (plan === 'free') return FREE_FEATURES
  return { ...PAID_FEATURES[plan], ...entitlement.features }
}

// Last plan this browser observed. Lets a real free→paid grant be reported even
// across reloads, while a plain refresh on an already-paid plan stays silent.
const LAST_PLAN_KEY = 'avenize_last_plan'

function emitEntitlementGranted(plan: PlanKey): void {
  let previous: string | null = null
  try {
    previous = localStorage.getItem(LAST_PLAN_KEY)
  } catch {
    /* storage unavailable — treat as a first observation */
  }
  if (plan !== 'free' && previous === 'free') {
    trackEntitlementGranted({ plan, previousPlan: 'free' })
  }
  try {
    localStorage.setItem(LAST_PLAN_KEY, plan)
  } catch {
    /* ignore */
  }
}

export function useEntitlement(feature: FeatureKey) {
  const { staff } = useAuth()
  const businessId = useActiveBusinessId(staff)
  const { loading: businessLoading } = useBusiness()
  const [entitlement, setEntitlement] = useState<BusinessEntitlement | null>(null)
  const [teamCount, setTeamCount] = useState(0)
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    if (businessLoading) { setEntitlement(null); setTeamCount(0); setLoading(true); return }
    if (!businessId) { setEntitlement(null); setTeamCount(0); setLoading(false); return }
    let cancelled = false
    setEntitlement(null); setTeamCount(0); setLoading(true)
    const load = async () => {
      try {
        const { data } = await supabase.from('business_entitlements').select('*')
          .eq('business_id', businessId).maybeSingle()
        const { count } = await supabase.from('staff').select('id', { count: 'exact', head: true })
          .eq('business_id', businessId)
          .not('active', 'is', false)
          .not('is_active', 'is', false)
        if (!cancelled) {
          const next = (data as BusinessEntitlement | null)
          if (next) emitEntitlementGranted(normalizePlan(next.plan))
          setEntitlement(next)
          setTeamCount(count || 0)
        }
      } catch (err) {
        if (!cancelled) { setEntitlement(null); setTeamCount(0) }
        console.warn('Entitlements not available:', (err as any)?.message)
      } finally {
        if (!cancelled) setLoading(false)
      }
    }
    void load()
    return () => { cancelled = true }
  }, [businessId, businessLoading])

  const plan = normalizePlan(entitlement?.plan)
  const features = effectiveFeatures(entitlement)
  const teamLimit = entitlement?.team_limit || 3

  return {
    hasAccess: features[feature] === true,
    loading,
    plan,
    features,
    teamLimit,
    currentTeamCount: teamCount,
    canAddTeamMember: teamCount < teamLimit,
  }
}

export function useTeamLimit(businessIdOverride?: string | null) {
  const { staff } = useAuth()
  const activeBusinessId = useActiveBusinessId(staff)
  const { loading: businessLoading } = useBusiness()
  const businessId = businessIdOverride !== undefined ? businessIdOverride : activeBusinessId
  const [currentCount, setCurrentCount] = useState(0)
  const [limit, setLimit] = useState(3)
  const [loading, setLoading] = useState(false)

  useEffect(() => {
    let cancelled = false
    setCurrentCount(0)
    setLimit(3)
    setLoading(true)
    if (businessLoading) return () => { cancelled = true }
    setLoading(Boolean(businessId))
    if (!businessId) return () => { cancelled = true }

    Promise.all([
      supabase.from('business_entitlements').select('team_limit')
        .eq('business_id', businessId).maybeSingle(),
      supabase.from('staff').select('id', { count: 'exact', head: true })
        .eq('business_id', businessId)
        .not('active', 'is', false)
        .not('is_active', 'is', false),
    ]).then(([ent, members]) => {
      if (cancelled) return
      if (ent.data?.team_limit) setLimit(ent.data.team_limit)
      setCurrentCount(members.count || 0)
      setLoading(false)
    }).catch(() => {
      if (!cancelled) setLoading(false)
    })
    return () => { cancelled = true }
  }, [businessId, businessLoading])

  return { canAddMember: currentCount < limit, currentCount, limit, loading }
}

export function useEntitlements() {
  const { staff } = useAuth()
  const businessId = useActiveBusinessId(staff)
  const { loading: businessLoading } = useBusiness()
  const [entitlement, setEntitlement] = useState<BusinessEntitlement | null>(null)
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    if (businessLoading) { setEntitlement(null); setLoading(true); return }
    if (!businessId) { setEntitlement(null); setLoading(false); return }
    let cancelled = false
    setEntitlement(null); setLoading(true)
    supabase.from('business_entitlements').select('*')
      .eq('business_id', businessId).maybeSingle()
      .then(({ data, error }) => {
        if (!cancelled) {
          if (error) console.warn('Entitlements not available:', error.message)
          setEntitlement(data as BusinessEntitlement | null)
          setLoading(false)
        }
      })
    return () => { cancelled = true }
  }, [businessId, businessLoading])

  const plan = normalizePlan(entitlement?.plan)
  const features = effectiveFeatures(entitlement)
  const trialEndsAt = entitlement?.trial_ends_at ?? null
  const inTrial = trialIsActive(entitlement)
  const trialDaysLeft = trialEndsAt
    ? Math.max(0, Math.ceil((new Date(trialEndsAt).getTime() - Date.now()) / 86400000))
    : 0

  return {
    plan, features,
    teamLimit: entitlement?.team_limit || 3,
    loading, trialEndsAt, trialDaysLeft, inTrial,
  }
}
