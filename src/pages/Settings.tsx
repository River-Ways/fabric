import { Avatar } from '../components/ImageComponents'
import { Link } from 'react-router-dom'
import { useAuth } from '../lib/AuthContext'
import { Shield, Palette, Globe, Key, ChevronRight, User, Zap, Users, CreditCard, KeyRound, LayoutGrid } from 'lucide-react'
import { LANGUAGES, useLocale } from '../lib/LocaleContext'
import { CURRENCY_CATALOG } from '../lib/currencyCatalog'
import { useBranding } from '../lib/BrandingContext'

export default function Settings() {
  const { staff } = useAuth()
  const { branding, appearance, appearanceReady, appearanceSaving, appearanceError, updateAppearance } = useBranding()
  const workspaceAccent = /^#[0-9a-f]{6}$/i.test(branding.accent_color) ? branding.accent_color : '#C9FA00'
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

      {/* Personal appearance — independent from workspace branding. */}
      <section className="mb-6 rounded-2xl border border-[var(--av-border-strong)]/[0.08] bg-[var(--av-surface-elevated)] p-5" aria-labelledby="personal-appearance-heading">
        <div className="mb-4">
          <h2 id="personal-appearance-heading" className="font-semibold">Your appearance</h2>
          <p className="mt-1 text-xs text-[var(--av-text-muted)]">
            Personal display preferences. These do not change your company branding or other people's experience.
          </p>
        </div>
        <div className="grid gap-4 sm:grid-cols-2">
          <label className="block">
            <span className="mb-1 block text-sm font-medium">Theme</span>
            <select
              value={appearance.theme}
              onChange={(event) => updateAppearance({ theme: event.target.value as typeof appearance.theme })}
              disabled={!appearanceReady}
              className="w-full rounded-xl border border-[var(--av-border-strong)] bg-[var(--av-surface)] px-3 py-2 text-sm"
              aria-label="Personal appearance theme"
            >
              <option value="workspace">Workspace default</option>
              <option value="light">Light</option>
              <option value="dark">Dark</option>
              <option value="system">Follow device</option>
            </select>
          </label>
          <label className="block">
            <span className="mb-1 block text-sm font-medium">Corner radius</span>
            <select
              value={appearance.borderRadius}
              onChange={(event) => updateAppearance({ borderRadius: event.target.value as typeof appearance.borderRadius })}
              disabled={!appearanceReady}
              className="w-full rounded-xl border border-[var(--av-border-strong)] bg-[var(--av-surface)] px-3 py-2 text-sm"
              aria-label="Personal corner radius"
            >
              <option value="workspace">Workspace default</option>
              <option value="sm">Small</option>
              <option value="md">Medium</option>
              <option value="lg">Large</option>
              <option value="xl">Extra large</option>
            </select>
          </label>
          <div>
            <span className="mb-1 block text-sm font-medium">Personal accent</span>
            <div className="flex items-center gap-3">
              <input
                type="color"
                value={appearance.accentColor ?? workspaceAccent}
                onChange={(event) => updateAppearance({ accentColor: event.target.value })}
                disabled={!appearanceReady}
                aria-label="Personal accent colour"
                className="h-10 w-12 cursor-pointer rounded-lg border border-[var(--av-border-strong)] bg-transparent p-1"
              />
              <button
                type="button"
                onClick={() => updateAppearance({ accentColor: null })}
                disabled={!appearanceReady}
                className="rounded-lg border border-[var(--av-border-strong)] px-3 py-2 text-xs font-medium hover:bg-[var(--av-surface-2)]"
              >
                Use workspace accent
              </button>
            </div>
            <p className="mt-1 text-xs text-[var(--av-text-muted)]">Changes your interface accents only; the company palette stays intact and text contrast is adjusted automatically.</p>
          </div>
          <label className="block">
            <span className="mb-1 block text-sm font-medium">Interface density</span>
            <select
              value={appearance.density}
              onChange={(event) => updateAppearance({ density: event.target.value as typeof appearance.density })}
              disabled={!appearanceReady}
              className="w-full rounded-xl border border-[var(--av-border-strong)] bg-[var(--av-surface)] px-3 py-2 text-sm"
              aria-label="Personal interface density"
            >
              <option value="comfortable">Comfortable</option>
              <option value="compact">Compact</option>
            </select>
          </label>
          <label className="flex items-center gap-3 rounded-xl border border-[var(--av-border-strong)] p-3">
            <input
              type="checkbox"
              checked={appearance.reducedMotion}
              disabled={!appearanceReady}
              onChange={(event) => updateAppearance({ reducedMotion: event.target.checked })}
              className="h-4 w-4 accent-[var(--av-primary)]"
            />
            <span>
              <span className="block text-sm font-medium">Reduce motion</span>
              <span className="block text-xs text-[var(--av-text-muted)]">Minimise non-essential animation and transitions.</span>
            </span>
          </label>
        </div>
        <p role="status" aria-live="polite" className="mt-3 text-[11px] text-[var(--av-text-muted)]">
          {appearanceSaving ? 'Saving your preferences…' : appearanceError || 'Synced to your account'}
        </p>
      </section>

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
