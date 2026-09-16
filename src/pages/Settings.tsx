import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { useAuth } from '../lib/AuthContext'
import { Shield, Palette, Globe, Key, ChevronRight, User, Zap, Users, CreditCard, KeyRound, LayoutGrid, MapPin, Loader2, Languages, Clock3 } from 'lucide-react'
import { useLocale } from '../lib/LocaleContext'
import { resolveBusinessLocalization, setBusinessCountry, setUserLocalization, type BusinessLocalizationContext } from '../lib/localization'
import { supabase } from '../lib/supabase'

const LANGUAGE_OPTIONS = [
  { code: 'en', name: 'English' },
  { code: 'yo', name: 'Èdè Yorùbá' },
  { code: 'ha', name: 'Harshen Hausa' },
  { code: 'ig', name: 'Asụsụ Igbo' },
  { code: 'fr', name: 'Français' },
  { code: 'es', name: 'Español' },
  { code: 'ar', name: 'العربية' },
  { code: 'pt', name: 'Português' },
  { code: 'zh', name: '中文' },
  { code: 'hi', name: 'हिन्दी' },
]

const TIMEZONE_OPTIONS = [
  'Africa/Lagos', 'Africa/Accra', 'Africa/Johannesburg', 'Africa/Cairo',
  'Europe/London', 'Europe/Paris', 'Europe/Berlin', 'Europe/Lisbon',
  'America/New_York', 'America/Chicago', 'America/Denver', 'America/Los_Angeles',
  'America/Toronto', 'America/Sao_Paulo', 'Asia/Dubai', 'Asia/Kolkata',
  'Asia/Shanghai', 'Asia/Singapore', 'Asia/Tokyo', 'Australia/Sydney',
]

export default function Settings() {
  const { staff } = useAuth()
  const { translations } = useLocale()
  const tr = (key: string, fallback: string) => (translations as unknown as Record<string, string>)?.[key] || fallback
  const [context, setContext] = useState<BusinessLocalizationContext | null>(null)
  const [countries, setCountries] = useState<Array<{ country_code: string; country_name: string }>>([])
  const [country, setCountry] = useState('')
  const [language, setLanguage] = useState('en')
  const [timezone, setTimezone] = useState('Africa/Lagos')
  const [savingCountry, setSavingCountry] = useState(false)
  const [savingPreferences, setSavingPreferences] = useState(false)
  const [countryError, setCountryError] = useState<string | null>(null)
  const [preferenceError, setPreferenceError] = useState<string | null>(null)
  const [preferenceSaved, setPreferenceSaved] = useState(false)

  useEffect(() => {
    let active = true
    if (!staff?.business_id) return () => { active = false }
    Promise.all([
      resolveBusinessLocalization(staff.business_id),
      supabase.from('avenize_country_localizations').select('country_code,country_name').eq('is_active', true).order('country_name'),
    ]).then(([resolved, countryResult]) => {
      if (!active) return
      setContext(resolved)
      setCountry(resolved.country_code)
      setLanguage(resolved.locale || 'en')
      setTimezone(resolved.timezone || 'Africa/Lagos')
      if (!countryResult.error && countryResult.data) setCountries(countryResult.data)
    }).catch((error) => {
      if (active) setCountryError(error instanceof Error ? error.message : 'Unable to load regional settings.')
    })
    return () => { active = false }
  }, [staff?.business_id])

  const handleCountryChange = async (nextCountry: string) => {
    if (!staff?.business_id || !nextCountry || nextCountry === country) return
    setSavingCountry(true)
    setCountryError(null)
    try {
      const next = await setBusinessCountry(staff.business_id, nextCountry)
      setContext(next)
      setCountry(next.country_code)
      setLanguage(next.locale || language)
      setTimezone(next.timezone || timezone)
    } catch (error) {
      setCountryError(error instanceof Error ? error.message : 'Unable to update business country.')
    } finally {
      setSavingCountry(false)
    }
  }

  const handlePreferencesSave = async () => {
    setSavingPreferences(true)
    setPreferenceError(null)
    setPreferenceSaved(false)
    try {
      const next = await setUserLocalization({
        language,
        locale: language,
        timezone,
        countryCode: country || context?.country_code,
        countryConfirmed: true,
        countrySource: 'user_selected',
      })
      setContext(next)
      setPreferenceSaved(true)
      window.setTimeout(() => setPreferenceSaved(false), 3000)
    } catch (error) {
      setPreferenceError(error instanceof Error ? error.message : 'Unable to save language and timezone.')
    } finally {
      setSavingPreferences(false)
    }
  }

  const SETTINGS_ITEMS = [
    { to: '/app/settings/profile', icon: User, label: 'Profile', desc: 'Your account details', color: 'bg-purple-50 text-purple-500' },
    { to: '/app/settings/workspace', icon: LayoutGrid, label: 'Your Workspace', desc: 'Choose which tools you see', color: 'bg-indigo-50 text-indigo-500' },
    { to: '/app/subscription', icon: CreditCard, label: 'Subscription & Billing', desc: 'Plan, payments, invoices', color: 'bg-[#4285F4]/5 text-[#4285F4]' },
    { to: '/app/branding', icon: Palette, label: 'Branding', desc: 'Colors, logo, theme', color: 'bg-pink-50 text-pink-500' },
    { to: '/app/security', icon: Shield, label: 'Security', desc: '2FA, audit log', color: 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]' },
    { to: '/app/sso', icon: Key, label: 'Single Sign-On', desc: 'SAML, OIDC, Okta, Azure', color: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]' },
    { to: '/app/settings/api-keys', icon: KeyRound, label: 'API Keys', desc: 'Developer API access', color: 'bg-orange-50 text-orange-500' },
    { to: '/app/settings/webhooks', icon: Zap, label: 'Webhooks', desc: 'Outbound event delivery', color: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]' },
    { to: '/app/portal', icon: Users, label: 'Customer Portal', desc: 'Client self-service', color: 'bg-teal-50 text-teal-500' },
    { to: '/settings?lang', icon: Globe, label: 'Language', desc: 'i18n, timezone', color: 'bg-[var(--av-success-soft)] text-[var(--av-success)]' },
  ]

  return (
    <div className="pb-20">
      <h1 className="text-xl font-medium text-[var(--av-text)] mb-6">{tr('settings', 'Settings')}</h1>

      <div className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border-strong)]/[0.06] p-6 mb-6">
        <div className="flex items-start gap-3 mb-5">
          <div className="w-10 h-10 rounded-xl bg-[var(--av-primary-soft)] text-[var(--av-primary)] flex items-center justify-center">
            <MapPin size={18} />
          </div>
          <div className="flex-1">
            <p className="font-semibold">Business region</p>
            <p className="text-sm text-[var(--av-text)] mt-1">Country drives the business context used for currency, pricing, tax, payments, policies, features and regional defaults. IP detection is only a signal; it does not silently change this setting.</p>
          </div>
        </div>
        <div className="grid sm:grid-cols-2 gap-4">
          <label className="block">
            <span className="text-xs font-medium text-[var(--av-text)]">Operating country</span>
            <div className="relative mt-1.5">
              <select value={country} onChange={(e) => void handleCountryChange(e.target.value)} disabled={savingCountry || countries.length === 0} className="w-full appearance-none rounded-xl border border-[var(--av-border-strong)] bg-[var(--av-surface)] px-3 py-2.5 text-sm">
                {countries.map((item) => <option key={item.country_code} value={item.country_code}>{item.country_name} ({item.country_code})</option>)}
              </select>
              {savingCountry && <Loader2 size={16} className="absolute right-3 top-3 animate-spin" />}
            </div>
          </label>
          <div className="rounded-xl bg-[var(--av-surface-3)] p-3 text-sm">
            <p className="text-xs text-[var(--av-text)]">Resolved context</p>
            <p className="font-medium mt-1">{context?.currency_code || '—'} · {context?.locale || '—'}</p>
            <p className="text-xs text-[var(--av-text)] mt-1">{context?.timezone || '—'} · source: {context?.country_source || '—'}</p>
          </div>
        </div>
        {countryError && <p className="text-xs text-[var(--av-danger)] mt-3">{countryError}</p>}
      </div>

      <div className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border-strong)]/[0.06] p-6 mb-6">
        <div className="flex items-start gap-3 mb-5">
          <div className="w-10 h-10 rounded-xl bg-[var(--av-success-soft)] text-[var(--av-success)] flex items-center justify-center">
            <Languages size={18} />
          </div>
          <div className="flex-1">
            <p className="font-semibold">Language & time</p>
            <p className="text-sm text-[var(--av-text)] mt-1">These are personal preferences. They change how Avenize presents information to you without changing the business jurisdiction.</p>
          </div>
        </div>
        <div className="grid sm:grid-cols-2 gap-4">
          <label className="block">
            <span className="text-xs font-medium text-[var(--av-text)]">Language</span>
            <select value={language} onChange={(e) => setLanguage(e.target.value)} className="w-full mt-1.5 rounded-xl border border-[var(--av-border-strong)] bg-[var(--av-surface)] px-3 py-2.5 text-sm">
              {LANGUAGE_OPTIONS.map((item) => <option key={item.code} value={item.code}>{item.name}</option>)}
            </select>
          </label>
          <label className="block">
            <span className="text-xs font-medium text-[var(--av-text)]">Time zone</span>
            <div className="relative mt-1.5">
              <Clock3 size={15} className="absolute left-3 top-3 text-[var(--av-text)]" />
              <select value={timezone} onChange={(e) => setTimezone(e.target.value)} className="w-full rounded-xl border border-[var(--av-border-strong)] bg-[var(--av-surface)] pl-9 pr-3 py-2.5 text-sm">
                {TIMEZONE_OPTIONS.map((item) => <option key={item} value={item}>{item}</option>)}
              </select>
            </div>
          </label>
        </div>
        <div className="flex items-center justify-between gap-3 mt-4">
          <div>
            {preferenceError && <p className="text-xs text-[var(--av-danger)]">{preferenceError}</p>}
            {preferenceSaved && <p className="text-xs text-[var(--av-success)]">Preferences saved.</p>}
          </div>
          <button type="button" onClick={() => void handlePreferencesSave()} disabled={savingPreferences} className="rounded-xl bg-[var(--av-primary)] text-white px-4 py-2.5 text-sm font-medium disabled:opacity-50 flex items-center gap-2">
            {savingPreferences && <Loader2 size={15} className="animate-spin" />}
            Save preferences
          </button>
        </div>
      </div>

      <div className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border-strong)]/[0.06] p-6 mb-6">
        <div className="flex items-center gap-4">
          <div className="w-14 h-14 rounded-xl avenize-gradient flex items-center justify-center text-white text-xl font-bold">
            {staff?.full_name?.charAt(0) || staff?.name?.charAt(0) || '?'}
          </div>
          <div>
            <p className="font-semibold text-lg">{staff?.full_name || staff?.name || tr('user', 'User')}</p>
            <p className="text-sm text-[var(--av-text)]">{staff?.email}</p>
            <span className="inline-block mt-1 px-2 py-0.5 rounded-full bg-black/[0.05] text-xs capitalize">
              {staff?.role || tr('staff', 'Staff')}
            </span>
          </div>
        </div>
      </div>

      <div className="space-y-3">
        {SETTINGS_ITEMS.map((item) => {
          const Icon = item.icon
          return (
            <Link key={item.to} to={item.to} className="flex items-center gap-3 p-4 rounded-xl border border-[var(--av-border-strong)]/[0.06] hover:bg-[var(--av-surface-3)] transition-colors">
              <div className={`w-10 h-10 rounded-xl flex items-center justify-center ${item.color}`}><Icon size={18} /></div>
              <div className="flex-1">
                <p className="font-medium">{tr(`setting_${item.label.toLowerCase().replace(/\s+/g, '_')}`, item.label)}</p>
                <p className="text-xs text-[var(--av-text)]">{tr(`setting_${item.label.toLowerCase().replace(/\s+/g, '_')}_desc`, item.desc)}</p>
              </div>
              <ChevronRight size={16} className="text-[var(--av-text)]" />
            </Link>
          )
        })}
      </div>
    </div>
  )
}
