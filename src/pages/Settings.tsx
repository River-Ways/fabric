import { Avatar } from '../components/ImageComponents'
import { Link } from 'react-router-dom'
import { useAuth } from '../lib/AuthContext'
import { Shield, Palette, Globe, Key, ChevronRight, User, Zap, Users, CreditCard, KeyRound, LayoutGrid, Sun, Moon, Monitor } from 'lucide-react'
import { LANGUAGES, useLocale } from '../lib/LocaleContext'
import { CURRENCY_CATALOG } from '../lib/currencyCatalog'
import { useAppearance } from '../lib/BrandingContext'

export default function Settings() {
  const { staff } = useAuth()
  const { appearance, updateAppearance, appearanceSaving, appearanceError } = useAppearance()
  const { locale, currency, setCurrency, setLanguage, translations } = useLocale()
  const tr = (key: string, fallback: string) => (translations as unknown as Record<string, string>)?.[key] || fallback

  const SETTINGS_ITEMS = [
    { to: '/app/settings/profile', icon: User, label: 'Profile', desc: 'Your account details', color: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]' },
    { to: '/app/settings/workspace', icon: LayoutGrid, label: 'Your Workspace', desc: 'Choose which tools you see', color: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]' },
    { to: '/app/subscription', icon: CreditCard, label: 'Subscription & Billing', desc: 'Plan, payments, invoices', color: 'bg-[var(--av-primary)]/5 text-[var(--av-primary)]' },
    { to: '/app/branding', icon: Palette, label: 'Branding', desc: 'Workspace identity, logo and brand assets', color: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]' },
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
            <span className="inline-block mt-1 px-2 py-0.5 rounded-full bg-[var(--av-surface-2)] text-[var(--av-text)] text-xs capitalize">
              {staff?.role || tr('staff', 'Staff')}
            </span>
          </div>
        </div>
      </div>


      <section className="mt-6 rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-5" aria-labelledby="personal-appearance-heading">
        <div className="mb-4">
          <h2 id="personal-appearance-heading" className="font-semibold">Personal appearance</h2>
          <p className="mt-1 text-sm text-[var(--av-text-muted)]">These preferences belong to your account and follow you across workspaces. They do not change your company branding.</p>
        </div>
        <div className="grid grid-cols-3 gap-2" role="group" aria-label="Colour theme">
          {([{ value: 'light', label: 'Light', icon: Sun }, { value: 'dark', label: 'Dark', icon: Moon }, { value: 'system', label: 'System', icon: Monitor }] as const).map((option) => {
            const Icon = option.icon
            const selected = appearance.theme_mode === option.value
            return <button key={option.value} type="button" aria-pressed={selected} onClick={() => void updateAppearance({ theme_mode: option.value })} className={`flex flex-col items-center gap-2 rounded-xl border p-3 text-sm transition-colors ${selected ? 'border-[var(--av-accent)] bg-[var(--av-accent-soft)]' : 'border-[var(--av-border)] hover:bg-[var(--av-surface-2)]'}`}><Icon size={18} />{option.label}</button>
          })}
        </div>
        <div className="mt-5 grid gap-4 sm:grid-cols-2">
          <label className="flex items-center justify-between gap-3 text-sm"><span><span className="block font-medium">Accent colour</span><span className="text-xs text-[var(--av-text-muted)]">Personal highlights, focus and accents</span></span><input aria-label="Personal accent colour" type="color" value={appearance.accent_color} onChange={(event) => void updateAppearance({ accent_color: event.target.value.toUpperCase() })} className="h-10 w-14 cursor-pointer rounded-lg border border-[var(--av-border)] bg-transparent p-1" /></label>
          <label className="flex flex-col gap-1 text-sm"><span className="font-medium">Corner style</span><select aria-label="Personal corner style" value={appearance.border_radius} onChange={(event) => void updateAppearance({ border_radius: event.target.value as typeof appearance.border_radius })} className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2"><option value="none">Square</option><option value="sm">Compact</option><option value="md">Balanced</option><option value="lg">Rounded</option><option value="xl">Soft</option><option value="2xl">Extra rounded</option></select></label>
        </div>
        <label className="mt-5 flex flex-col gap-1 text-sm"><span className="font-medium">Interface density</span><span className="text-xs text-[var(--av-text-muted)]">Choose the amount of space used in lists and work surfaces</span><select aria-label="Interface density" value={appearance.density} onChange={(event) => void updateAppearance({ density: event.target.value as typeof appearance.density })} className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2"><option value="comfortable">Comfortable</option><option value="compact">Compact</option></select></label>
        <label className="mt-5 flex items-center justify-between gap-4 text-sm"><span><span className="block font-medium">Reduce motion</span><span className="text-xs text-[var(--av-text-muted)]">Reduce non-essential motion; when off, follow your device's accessibility setting</span></span><input type="checkbox" checked={appearance.reduced_motion} onChange={(event) => void updateAppearance({ reduced_motion: event.target.checked })} className="h-4 w-4 accent-[var(--av-accent)]" /></label>
        <p className="mt-3 min-h-5 text-xs text-[var(--av-text-muted)]" role="status">{appearanceError || (appearanceSaving ? 'Saving your preferences…' : 'Your preferences are saved to your account.')}</p>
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
