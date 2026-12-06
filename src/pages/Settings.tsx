import { Avatar } from '../components/ImageComponents'
import { Link } from 'react-router-dom'
import { useAuth } from '../lib/AuthContext'
import { Shield, Palette, Globe, Key, ChevronRight, User, Zap, Users, CreditCard, KeyRound, LayoutGrid, RotateCcw } from 'lucide-react'
import { PERSONAL_ACCENTS, useAppearance } from '../lib/AppearanceContext'
import { LANGUAGES, useLocale } from '../lib/LocaleContext'
import { CURRENCY_CATALOG } from '../lib/currencyCatalog'

export default function Settings() {
  const { staff } = useAuth()
  const { accent, reduceMotion, theme, setAccent, setReduceMotion, setTheme, resetAppearance } = useAppearance()
  const { locale, currency, setCurrency, setLanguage, translations } = useLocale()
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
      <h1 className="text-xl font-medium text-[var(--av-text)] mb-6">{tr('settings', 'Settings')}</h1>

      {/* User Info */}
      <div className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border-strong)]/[0.06] p-6 mb-6">
        <div className="flex items-center gap-4">
          <Avatar name={staff?.full_name || staff?.name || 'User'} src={staff?.avatar_url} size={56} className="rounded-xl" />
          <div>
            <p className="font-semibold text-lg">{staff?.full_name || staff?.name || tr('user', 'User')}</p>
            <p className="text-sm text-[var(--av-text)]">{staff?.email}</p>
            <span className="inline-block mt-1 px-2 py-0.5 rounded-full bg-black/[0.05] text-xs capitalize">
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
              <div className="flex-1">
                <p className="font-medium">{tr(`setting_${item.label.toLowerCase().replace(/\s+/g, '_')}`, item.label)}</p>
                <p className="text-xs text-[var(--av-text)]">{tr(`setting_${item.label.toLowerCase().replace(/\s+/g, '_')}_desc`, item.desc)}</p>
              </div>
              <ChevronRight size={16} className="text-[var(--av-text)]" />
            </Link>
          )
        })}
      </div>
      <section aria-labelledby="personal-appearance-heading" className="mt-6 bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border-strong)]/[0.06] p-5">
        <div className="flex items-start justify-between gap-3">
          <div>
            <h2 id="personal-appearance-heading" className="font-medium">Personal appearance</h2>
            <p className="mt-1 text-xs text-[var(--av-text-muted)]">Your accent and motion preferences. These do not change your workspace logo, brand colors, or other members’ settings.</p>
          </div>
          <button type="button" onClick={resetAppearance} className="inline-flex items-center gap-1 text-xs text-[var(--av-text-muted)] hover:text-[var(--av-text)]">
            <RotateCcw size={14} /> Reset
          </button>
        </div>
        <fieldset className="mt-4">
          <legend className="text-sm font-medium mb-3">Personal accent</legend>
          <div className="flex flex-wrap gap-3">
            {PERSONAL_ACCENTS.map((item) => (
              <button key={item.id} type="button" onClick={() => setAccent(item.id)} aria-pressed={accent === item.id} aria-label={item.label}
                className="flex items-center gap-2 rounded-lg border px-3 py-2 text-xs focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2"
                style={{ borderColor: accent === item.id ? item.focus : 'var(--av-border-strong)' }}>
                <span aria-hidden="true" className="h-4 w-4 rounded-full border border-black/10" style={{ backgroundColor: item.value }} />
                {item.label}
                {accent === item.id && <span className="sr-only">Selected</span>}
              </button>
            ))}
          </div>
          <p className="mt-2 text-xs text-[var(--av-text-muted)]">This is a personal highlight color; workspace branding remains unchanged.</p>
        </fieldset>
        <fieldset className="mt-5">
          <legend className="text-sm font-medium mb-3">Appearance mode</legend>
          <div className="grid grid-cols-2 md:grid-cols-4 gap-2" role="group" aria-label="Appearance mode">
            {(['workspace', 'system', 'light', 'dark'] as const).map((mode) => (
              <button key={mode} type="button" onClick={() => setTheme(mode)} aria-pressed={theme === mode}
                className="rounded-lg border px-3 py-2 text-sm capitalize focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2"
                style={{ borderColor: theme === mode ? 'var(--av-user-accent)' : 'var(--av-border-strong)', backgroundColor: theme === mode ? 'color-mix(in srgb, var(--av-user-accent) 12%, transparent)' : 'transparent' }}>
                {mode === 'workspace' ? 'Workspace' : mode === 'system' ? 'System' : mode === 'light' ? 'Light' : 'Dark'}
              </button>
            ))}
          </div>
          <p className="mt-2 text-xs text-[var(--av-text-muted)]">Workspace follows the business theme. Choose System, Light, or Dark to override it for your account; System follows this device’s appearance setting.</p>
        </fieldset>
        <label className="mt-5 flex items-center justify-between gap-4 cursor-pointer">
          <span>
            <span className="block text-sm font-medium">Reduce motion</span>
            <span className="block text-xs text-[var(--av-text-muted)]">Reduce interface animation on this device.</span>
          </span>
          <input type="checkbox" checked={reduceMotion} onChange={(event) => setReduceMotion(event.target.checked)} className="h-4 w-4 accent-[var(--av-primary)]" />
        </label>
        <p className="mt-3 text-[11px] text-[var(--av-text-muted)]">Saved on this device for your signed-in account. Cross-device sync is not enabled yet.</p>
      </section>

      <div className="mt-6 bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border-strong)]/[0.06] p-5">
        <div className="flex items-center gap-3">
          <div className="w-10 h-10 rounded-xl flex items-center justify-center bg-[var(--av-primary-soft)] text-[var(--av-primary)]">
            <span className="text-lg font-semibold">$</span>
          </div>
          <div className="flex-1 min-w-0">
            <p className="font-medium">{tr('currency', 'Currency')}</p>
            <p className="text-xs text-[var(--av-text)]">Choose the currency Avenize uses to display your business amounts. This is independent of your country.</p>
          </div>
          <select
            value={currency}
            onChange={(event) => setCurrency(event.target.value)}
            aria-label={tr('currency', 'Currency')}
            className="max-w-[230px] rounded-xl border border-[var(--av-border-strong)] bg-[var(--av-surface)] px-3 py-2 text-sm"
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
          <div className="flex-1">
            <p className="font-medium">{tr('language', 'Language')}</p>
            <p className="text-xs text-[var(--av-text)]">{tr('language_desc', 'Choose the language used by Avenize where translations are available.')}</p>
          </div>
          <select
            value={locale.language}
            onChange={(event) => setLanguage(event.target.value)}
            aria-label={tr('language', 'Language')}
            className="rounded-xl border border-[var(--av-border-strong)] bg-[var(--av-surface)] px-3 py-2 text-sm"
          >
            {LANGUAGES.map((language) => (
              <option key={language.code} value={language.code}>
                {language.nativeName}
              </option>
            ))}
          </select>
        </div>
      </div>
    </div>
  )
}
