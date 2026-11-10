import { Avatar } from '../components/ImageComponents'
import { AvenizePageHeader } from '../components/AvenizePageHeader'
import { Link } from 'react-router-dom'
import { useAuth } from '../lib/AuthContext'
import { Shield, Palette, Globe, Key, ChevronRight, User, Zap, Users, CreditCard, KeyRound, LayoutGrid, Clock } from 'lucide-react'
import { LANGUAGES, useLocale } from '../lib/LocaleContext'
import { GLOBAL_LANGUAGE_REGISTRY } from '../lib/languageRegistry'
import { CURRENCY_CATALOG } from '../lib/currencyCatalog'
import { formatTimeZoneLabel, getSupportedTimeZones, groupTimeZones } from '../lib/timezoneCatalog'

export default function Settings() {
  const { staff } = useAuth()
  const { locale, currency, setCurrency, setLanguage, setTimezone, translations } = useLocale()
  const timeZoneGroups = groupTimeZones(getSupportedTimeZones())
  const currentTimeZoneRegion = locale.timezone.includes('/') ? locale.timezone.split('/')[0] : 'Other'
  if (!timeZoneGroups[currentTimeZoneRegion]?.includes(locale.timezone)) {
    timeZoneGroups[currentTimeZoneRegion] = [...(timeZoneGroups[currentTimeZoneRegion] ?? []), locale.timezone].sort((a, b) => a.localeCompare(b))
  }
  const tr = (key: string, fallback: string) => (translations as unknown as Record<string, string>)?.[key] || fallback

  const SETTINGS_ITEMS = [
    { to: '/app/settings/profile', icon: User, label: 'Profile', desc: 'Your account details', color: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]' },
    { to: '/app/settings/workspace', icon: LayoutGrid, label: 'Your Workspace', desc: 'Choose which tools you see', color: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]' },
    { to: '/app/subscription', icon: CreditCard, label: 'Subscription & Billing', desc: 'Plan, payments, invoices', color: 'bg-[var(--av-primary)]/5 text-[var(--av-primary)]' },
    { to: '/app/branding', icon: Palette, label: 'Branding', desc: 'Colors, logo, theme', color: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]' },
    { to: '/app/security', icon: Shield, label: 'Security', desc: '2FA, audit log', color: 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]' },
    { to: '/app/sso', icon: Key, label: 'Single Sign-On', desc: 'SAML, OIDC, Okta, Azure', color: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]' },
    { to: '/app/settings/api-keys', icon: KeyRound, label: 'API Keys', desc: 'Developer API access', color: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]' },
    { to: '/app/settings/webhooks', icon: Zap, label: 'Webhooks', desc: 'Outbound event delivery', color: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]' },
    { to: '/app/portal', icon: Users, label: 'Customer Portal', desc: 'Client self-service', color: 'bg-[var(--av-success-soft)] text-[var(--av-success)]' },
  ]

  return (
    <div className="pb-20" data-avenize-surface="settings" data-avenize-perspective="see-understand-decide-act-learn-improve">
      <AvenizePageHeader title={tr('settings', 'Settings')} />

      {/* User Info */}
      <div className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border-strong)]/[0.06] p-6 mb-6">
        <div className="flex items-center gap-4">
          <Avatar name={staff?.full_name || staff?.name || 'User'} src={staff?.avatar_url} size={56} className="rounded-xl" />
          <div className="min-w-0">
            <p className="font-semibold text-lg text-[var(--av-text)]">{staff?.full_name || staff?.name || tr('user', 'User')}</p>
            <p className="text-sm text-[var(--av-text-muted)] break-words">{staff?.email}</p>
            <span className="inline-block mt-1 px-2 py-0.5 rounded-full bg-[var(--av-surface-2)] text-xs text-[var(--av-text-muted)] capitalize">
              {staff?.role || tr('staff', 'Staff')}
            </span>
          </div>
        </div>
      </div>

      {/* Settings Links */}
      <div className="space-y-3">
        {SETTINGS_ITEMS.map((item) => {
          const Icon = item.icon
          return (
            <Link
              key={item.to}
              to={item.to}
              className="flex items-center gap-3 p-4 rounded-xl border border-[var(--av-border-strong)]/[0.06] hover:bg-[var(--av-surface-3)] transition-colors"
            >
              <div className={`w-10 h-10 rounded-xl flex items-center justify-center ${item.color}`}>
                <Icon size={18} />
              </div>
              <div className="flex-1 min-w-0">
                <p className="font-medium text-[var(--av-text)]">{tr(`setting_${item.label.toLowerCase().replace(/\s+/g, '_')}`, item.label)}</p>
                <p className="text-xs text-[var(--av-text-muted)]">{tr(`setting_${item.label.toLowerCase().replace(/\s+/g, '_')}_desc`, item.desc)}</p>
              </div>
              <ChevronRight size={16} className="text-[var(--av-text-muted)]" />
            </Link>
          )
        })}
      </div>
      <div className="mt-6 bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border-strong)]/[0.06] p-5">
        <div className="flex items-center gap-3">
          <div className="w-10 h-10 rounded-xl flex items-center justify-center bg-[var(--av-primary-soft)] text-[var(--av-primary)]">
            <span className="text-lg font-semibold">$</span>
          </div>
          <div className="flex-1 min-w-0">
            <p className="font-medium text-[var(--av-text)]">{tr('currency', 'Currency')}</p>
            <p className="text-xs text-[var(--av-text-muted)]">Choose the currency Avenize uses to display your business amounts. This is independent of your country.</p>
          </div>
          <select
            value={currency}
            onChange={(event) => setCurrency(event.target.value)}
            aria-label={tr('currency', 'Currency')}
            className="max-w-[230px] rounded-xl border border-[var(--av-border-strong)] bg-[var(--av-surface)] text-[var(--av-text)] px-3 py-2 text-sm"
          >
            {CURRENCY_CATALOG.map((item) => (
              <option key={item.code} value={item.code}>
                {item.code} — {item.name} ({item.symbol})
              </option>
            ))}
          </select>
        </div>
        <p className="mt-3 text-xs text-[var(--av-text-muted)]">Your location can remain Nigeria while your business currency is USD, GBP, EUR, NGN, or another supported currency.</p>
      </div>

      <div className="mt-6 bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border-strong)]/[0.06] p-5">
        <div className="flex items-center gap-3">
          <div className="w-10 h-10 rounded-xl flex items-center justify-center bg-[var(--av-success-soft)] text-[var(--av-success)]">
            <Globe size={18} />
          </div>
          <div className="flex-1 min-w-0">
            <p className="font-medium text-[var(--av-text)]">{tr('language', 'Language')}</p>
            <p className="text-xs text-[var(--av-text-muted)]">{tr('language_desc', 'Choose the language used by Avenize where translations are available.')}</p>
          </div>
          <select
            value={locale.language}
            onChange={(event) => setLanguage(event.target.value)}
            aria-label={tr('language', 'Language')}
            aria-describedby="settings-language-availability"
            className="w-full max-w-[280px] rounded-xl border border-[var(--av-border-strong)] bg-[var(--av-surface)] text-[var(--av-text)] px-3 py-2 text-sm sm:w-auto"
          >
            {GLOBAL_LANGUAGE_REGISTRY.map((language) => (
              <option
                key={language.code}
                value={language.code}
                disabled={language.rollout !== 'live'}
              >
                {language.nativeName} ({language.code}){language.rollout === 'live' ? '' : ' — Coming soon'}
              </option>
            ))}
          </select>
        </div>
        <p id="settings-language-availability" className="mt-3 text-xs text-[var(--av-text-muted)]">
          {LANGUAGES.length} languages available now · {GLOBAL_LANGUAGE_REGISTRY.length} in the global catalog.
          Planned languages stay disabled until their complete translation catalogs pass coverage checks.
        </p>
      </div>

      <div className="mt-6 bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border-strong)]/[0.06] p-5">
        <div className="flex flex-col sm:flex-row sm:items-center gap-3">
          <div className="w-10 h-10 shrink-0 rounded-xl flex items-center justify-center bg-[var(--av-primary-soft)] text-[var(--av-primary)]">
            <Clock size={18} />
          </div>
          <div className="flex-1 min-w-0">
            <p className="font-medium text-[var(--av-text)]">{tr('timezone', 'Time zone')}</p>
            <p className="text-xs text-[var(--av-text-muted)]">{tr('timezoneDescription', 'Dates and times across your workspace use this IANA time zone.')}</p>
          </div>
          <select
            value={locale.timezone}
            onChange={(event) => setTimezone(event.target.value)}
            aria-label={tr('workspaceTimezone', 'Workspace time zone')}
            className="w-full sm:max-w-[320px] rounded-xl border border-[var(--av-border-strong)] bg-[var(--av-surface)] text-[var(--av-text)] px-3 py-2 text-sm"
          >
            {Object.entries(timeZoneGroups).map(([region, zones]) => (
              <optgroup key={region} label={region}>
                {zones.map((zone) => <option key={zone} value={zone}>{formatTimeZoneLabel(zone)}</option>)}
              </optgroup>
            ))}
          </select>
        </div>
        <p className="mt-3 text-xs text-[var(--av-text-muted)]">{tr('timezoneHint', 'New workspaces start with your browser time zone. You can change this independently of your language and business currency.')}</p>
      </div>
    </div>
  )
}
