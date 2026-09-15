import { supabase } from './supabase'

export type SupportedLocale = 'en' | 'fr' | 'es' | 'pt' | 'de' | 'ar'

export type RegionalSettings = {
  locale: SupportedLocale | string
  countryCode: string
  currency: string
  currencyDisplay: 'symbol' | 'code'
  timezone: string
  dateFormat: string
  firstDayOfWeek: 0 | 1
  numberSystem: string
}

export type BusinessLocalizationContext = {
  business_id: string
  country_code: string
  country_name: string
  country_source: string
  currency_code: string
  locale: string
  timezone: string
  pricing_region: string
  policy_region: string
  feature_region: string
  tax_engine_key: string | null
  payroll_engine_key: string | null
  payment_engine_key: string | null
  banking_engine_key: string | null
  fiscal_year_start_month: number
  workweek_days: number[]
  holiday_calendar_key: string
  measurement_system: string
}

export type BusinessRegionalContext = BusinessLocalizationContext & {
  user_language: string
  user_timezone: string
  features: Array<{
    feature_key: string
    availability: 'enabled' | 'restricted' | 'unavailable' | string
    reason: string | null
    metadata: Record<string, unknown>
  }>
  policies: Array<{
    policy_key: string
    policy_version: string
    status: string
    required: boolean
    content_reference: string | null
    effective_at: string | null
  }>
}

export const DEFAULT_REGIONAL_SETTINGS: RegionalSettings = {
  locale: 'en',
  countryCode: 'NG',
  currency: 'NGN',
  currencyDisplay: 'symbol',
  timezone: 'Africa/Lagos',
  dateFormat: 'dd/MM/yyyy',
  firstDayOfWeek: 1,
  numberSystem: 'latn',
}

export function formatLocalizedCurrency(amount: number, settings: RegionalSettings) {
  return new Intl.NumberFormat(`${settings.locale}-${settings.countryCode}`, {
    style: 'currency',
    currency: settings.currency,
    currencyDisplay: settings.currencyDisplay,
    maximumFractionDigits: 2,
  }).format(amount)
}

export function formatLocalizedNumber(amount: number, settings: RegionalSettings) {
  return new Intl.NumberFormat(`${settings.locale}-${settings.countryCode}`, {
    maximumFractionDigits: 2,
  }).format(amount)
}

export async function resolveBusinessLocalization(businessId: string) {
  const { data, error } = await supabase.rpc('resolve_business_context', { p_business_id: businessId })
  if (error) throw error
  return data as BusinessLocalizationContext
}

export async function getBusinessRegionalContext(businessId: string) {
  const { data, error } = await supabase.rpc('get_business_regional_context', { p_business_id: businessId })
  if (error) throw error
  return data as BusinessRegionalContext
}

export async function setBusinessCountry(
  businessId: string,
  countryCode: string,
  source: 'user_selected' | 'business_profile' = 'user_selected',
) {
  const { data, error } = await supabase.rpc('set_business_country', {
    p_business_id: businessId,
    p_country_code: countryCode,
    p_source: source,
  })
  if (error) throw error
  return data as BusinessLocalizationContext
}

export async function setUserLocalization(input: {
  language?: string
  timezone?: string
  locale?: string
  countryCode?: string
  countryConfirmed?: boolean
  countrySource?: 'user_selected' | 'ip' | 'browser' | 'system'
}) {
  const { data, error } = await supabase.rpc('set_user_localization', {
    p_language: input.language ?? null,
    p_timezone: input.timezone ?? null,
    p_locale: input.locale ?? null,
    p_country_code: input.countryCode ?? null,
    p_country_confirmed: input.countryConfirmed ?? false,
    p_country_source: input.countrySource ?? 'user_selected',
  })
  if (error) throw error
  return data as BusinessRegionalContext
}

export async function getContextPricing(businessId: string, billingCycle: 'monthly' | 'yearly' = 'monthly') {
  const { data, error } = await supabase.rpc('get_context_pricing', {
    p_business_id: businessId,
    p_billing_cycle: billingCycle,
  })
  if (error) throw error
  return data as {
    country_code: string
    pricing_region: string
    currency_code: string
    billing_cycle: 'monthly' | 'yearly'
    plans: Array<{
      plan_code: string
      currency_code: string
      amount_minor: number
      tax_inclusive: boolean
    }>
  }
}
