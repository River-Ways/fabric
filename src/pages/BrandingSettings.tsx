import { useState } from 'react'
import { useBranding } from '../lib/BrandingContext'
import { useToast } from '../components/Toast'
import { Palette, Upload, Image, Globe, RotateCcw } from 'lucide-react'

const PRESET_THEMES = [
  { name: 'Avenize Default', primary: '#08070C', accent: '#C9FA00', label: 'Signature' },
  { name: 'Ocean Blue', primary: '#0EA5E9', accent: '#06B6D4', label: 'Ocean' },
  { name: 'Forest Green', primary: '#10B981', accent: '#34D399', label: 'Nature' },
  { name: 'Sunset Orange', primary: '#F97316', accent: '#FBBF24', label: 'Warm' },
  { name: 'Rose Pink', primary: '#71717A', accent: '#52525B', label: 'Creative' },
  { name: 'Slate Dark', primary: '#111111', accent: '#52525B', label: 'Dark Mode' },
]

export default function BrandingSettings() {
  const { branding, loading, saving, error, updateBranding, uploadLogo, resetBranding } = useBranding()
  const { showToast } = useToast()
  const [uploading, setUploading] = useState(false)
  const [activeTab, setActiveTab] = useState<'colors' | 'logo' | 'social'>('colors')

  const handleLogoUpload = async (e: React.ChangeEvent<HTMLInputElement>, type: 'logo' | 'logo_dark' | 'favicon' = 'logo') => {
    const file = e.target.files?.[0]
    if (!file) return

    if (!file.type.startsWith('image/')) {
      showToast('Please upload an image file', 'error')
      return
    }

    if (file.size > 5 * 1024 * 1024) {
      showToast('Logo must be less than 5MB', 'error')
      return
    }

    setUploading(true)
    const url = await uploadLogo(file, type)
    if (url) {
      showToast('Logo uploaded!', 'success')
    } else {
      showToast('Failed to upload logo', 'error')
    }
    setUploading(false)
  }

  const handleReset = async () => {
    if (!confirm('Reset all branding to defaults?')) return
    await resetBranding()
    showToast('Branding reset to defaults', 'success')
  }

  if (loading) {
    return (
      <div className="animate-pulse space-y-4">
        <div className="h-8 bg-[var(--av-surface-2)] rounded w-48" />
        <div className="h-64 bg-[var(--av-surface-2)] rounded" />
      </div>
    )
  }

  return (
    <div className="pb-20">
      <div className="flex items-center justify-between mb-6">
        <div>
          <h1 className="text-xl font-medium text-[var(--av-text)]">Branding</h1>
          <p className="text-sm text-[var(--av-text)] mt-0.5">Manage your workspace identity and branded assets</p>
        </div>
        <button
          onClick={handleReset}
          className="flex items-center gap-2 px-3 py-2 rounded-lg border border-[var(--av-border)] text-sm hover:bg-[var(--av-surface-2)]"
        >
          <RotateCcw size={14} />
          Reset
        </button>
      </div>

      <p
        role={error ? 'alert' : 'status'}
        aria-live="polite"
        className={`mb-4 text-xs ${error ? 'text-[var(--av-danger)]' : 'text-[var(--av-text-muted)]'}`}
      >
        {error || (saving ? 'Saving workspace branding…' : 'Workspace branding changes save automatically.')}
      </p>

      {/* Tabs */}
      <div className="flex gap-1 bg-[var(--av-surface)] rounded-xl p-1 border border-[var(--av-border)] mb-6 w-fit">
        {[
          { id: 'colors', label: 'Colors', icon: Palette },
          { id: 'logo', label: 'Logo', icon: Image },
          
          { id: 'social', label: 'Social Links', icon: Globe },
        ].map((tab) => {
          const Icon = tab.icon
          return (
            <button
              key={tab.id}
              onClick={() => setActiveTab(tab.id as typeof activeTab)}
              className={`flex items-center gap-1.5 px-4 py-2 rounded-lg text-sm font-medium transition ${
                activeTab === tab.id
                  ? 'avenize-gradient text-[var(--av-action-text)]'
                  : 'text-[var(--av-text)] hover:text-[var(--av-text)]'
              }`}
            >
              <Icon size={14} />
              {tab.label}
            </button>
          )
        })}
      </div>

      {/* COLORS TAB */}
      {activeTab === 'colors' && (
        <div className="space-y-6">
          {/* Preset Themes */}
          <div className="bg-[var(--av-surface)] rounded-2xl border border-[var(--av-border)] p-6">
            <h2 className="text-sm font-medium mb-1">Workspace brand presets</h2>
            <p className="mb-4 text-xs text-[var(--av-text-muted)]">These colours are for workspace-branded materials. They do not change your personal Avenize appearance.</p>
            <div className="grid grid-cols-2 md:grid-cols-3 gap-3">
              {PRESET_THEMES.map((theme) => (
                <button
                  key={theme.name}
                  onClick={() => updateBranding({ primary_color: theme.primary, accent_color: theme.accent })}
                  className={`p-4 rounded-xl border-2 transition ${
                    branding.primary_color === theme.primary
                      ? 'border-[var(--av-primary)]'
                      : 'border-transparent bg-[var(--av-surface-2)]'
                  }`}
                >
                  <div className="flex gap-2 mb-2">
                    <div className="w-6 h-6 rounded-lg" style={{ backgroundColor: theme.primary }} />
                    <div className="w-6 h-6 rounded-lg" style={{ backgroundColor: theme.accent }} />
                  </div>
                  <p className="text-sm font-medium">{theme.label}</p>
                </button>
              ))}
            </div>
          </div>

          {/* Custom Colors */}
          <div className="bg-[var(--av-surface)] rounded-2xl border border-[var(--av-border)] p-6">
            <h2 className="text-sm font-medium mb-1">Workspace brand colours</h2>
            <p className="mb-4 text-xs text-[var(--av-text-muted)]">Used on branded assets and customer-facing materials, separately from your personal theme.</p>
            <div className="grid md:grid-cols-2 gap-4">
              <div>
                <label className="text-xs text-[var(--av-text)] block mb-1">Primary Color</label>
                <div className="flex gap-2">
                  <input
                    type="color"
                    value={branding.primary_color}
                    onChange={(e) => updateBranding({ primary_color: e.target.value })}
                    className="w-10 h-10 rounded-lg border cursor-pointer"
                  />
                  <input
                    type="text"
                    value={branding.primary_color}
                    onChange={(e) => updateBranding({ primary_color: e.target.value })}
                    className="flex-1 px-3 rounded-lg border text-sm font-mono"
                  />
                </div>
                <p className="text-xs text-[var(--av-text)] mt-1">Primary colour for your workspace brand identity and branded assets</p>
              </div>

              <div>
                <label className="text-xs text-[var(--av-text)] block mb-1">Accent Color</label>
                <div className="flex gap-2">
                  <input
                    type="color"
                    value={branding.accent_color}
                    onChange={(e) => updateBranding({ accent_color: e.target.value })}
                    className="w-10 h-10 rounded-lg border cursor-pointer"
                  />
                  <input
                    type="text"
                    value={branding.accent_color}
                    onChange={(e) => updateBranding({ accent_color: e.target.value })}
                    className="flex-1 px-3 rounded-lg border text-sm font-mono"
                  />
                </div>
                <p className="text-xs text-[var(--av-text)] mt-1">Secondary accent for workspace-branded previews and materials</p>
              </div>

              <div>
                <label className="text-xs text-[var(--av-text)] block mb-1">Background</label>
                <div className="flex gap-2">
                  <input
                    type="color"
                    value={branding.background_color}
                    onChange={(e) => updateBranding({ background_color: e.target.value })}
                    className="w-10 h-10 rounded-lg border cursor-pointer"
                  />
                  <input
                    type="text"
                    value={branding.background_color}
                    onChange={(e) => updateBranding({ background_color: e.target.value })}
                    className="flex-1 px-3 rounded-lg border text-sm font-mono"
                  />
                </div>
              </div>

              <div>
                <label className="text-xs text-[var(--av-text)] block mb-1">Surface</label>
                <div className="flex gap-2">
                  <input
                    type="color"
                    value={branding.surface_color}
                    onChange={(e) => updateBranding({ surface_color: e.target.value })}
                    className="w-10 h-10 rounded-lg border cursor-pointer"
                  />
                  <input
                    type="text"
                    value={branding.surface_color}
                    onChange={(e) => updateBranding({ surface_color: e.target.value })}
                    className="flex-1 px-3 rounded-lg border text-sm font-mono"
                  />
                </div>
              </div>
            </div>
          </div>

          {/* Dark Mode Colors */}
          <div className="bg-[var(--av-surface)] rounded-2xl border border-[var(--av-border)] p-6">
            <h2 className="text-sm font-medium mb-4">Dark Mode Colors</h2>
            <div className="grid md:grid-cols-2 gap-4">
              <div>
                <label className="text-xs text-[var(--av-text)] block mb-1">Primary (Dark)</label>
                <div className="flex gap-2">
                  <input
                    type="color"
                    value={branding.dark_primary_color}
                    onChange={(e) => updateBranding({ dark_primary_color: e.target.value })}
                    className="w-10 h-10 rounded-lg border cursor-pointer"
                  />
                  <input
                    type="text"
                    value={branding.dark_primary_color}
                    onChange={(e) => updateBranding({ dark_primary_color: e.target.value })}
                    className="flex-1 px-3 rounded-lg border text-sm font-mono"
                  />
                </div>
              </div>

              <div>
                <label className="text-xs text-[var(--av-text)] block mb-1">Background (Dark)</label>
                <div className="flex gap-2">
                  <input
                    type="color"
                    value={branding.dark_background_color}
                    onChange={(e) => updateBranding({ dark_background_color: e.target.value })}
                    className="w-10 h-10 rounded-lg border cursor-pointer"
                  />
                  <input
                    type="text"
                    value={branding.dark_background_color}
                    onChange={(e) => updateBranding({ dark_background_color: e.target.value })}
                    className="flex-1 px-3 rounded-lg border text-sm font-mono"
                  />
                </div>
              </div>
            </div>
          </div>

          {/* Preview */}
          <div className="bg-[var(--av-surface)] rounded-2xl border border-[var(--av-border)] p-6">
            <h2 className="text-sm font-medium mb-4">Preview</h2>
            <div
              className="rounded-xl p-6 border border-[var(--av-border)]"
              style={{ backgroundColor: branding.background_color }}
            >
              <div
                className="rounded-xl p-4 shadow-sm"
                style={{ backgroundColor: branding.surface_color }}
              >
                <div className="flex items-center gap-3 mb-4">
                  <div
                    className="w-10 h-10 rounded-lg flex items-center justify-center font-bold"
                    style={{ background: `linear-gradient(135deg, ${branding.primary_color}, ${branding.accent_color})`, color: branding.text_color }}
                  >
                    A
                  </div>
                  <div>
                    <p className="font-medium" style={{ color: branding.text_color }}>
                      {branding.custom_name || 'Avenize'}
                    </p>
                    <p className="text-sm opacity-50" style={{ color: branding.text_color }}>
                      {branding.custom_tagline || 'Your Business OS'}
                    </p>
                  </div>
                </div>
                {/* Style samples, not controls: rendered as spans so they are
                    not focusable or announced as actions. */}
                <span
                  aria-hidden="true"
                  className="inline-block px-4 py-2 rounded-lg text-sm font-medium mr-2"
                  style={{ background: `linear-gradient(135deg, ${branding.primary_color}, ${branding.accent_color})`, color: branding.text_color }}
                >
                  Primary Button
                </span>
                <span
                  aria-hidden="true"
                  className="inline-block px-4 py-2 rounded-lg border text-sm"
                  style={{ borderColor: branding.accent_color, color: branding.accent_color }}
                >
                  Secondary
                </span>
              </div>
            </div>
          </div>
        </div>
      )}

      {/* LOGO TAB */}
      {activeTab === 'logo' && (
        <div className="space-y-6">
          <div className="bg-[var(--av-surface)] rounded-2xl border border-[var(--av-border)] p-6">
            <h2 className="text-sm font-medium mb-4">Logo</h2>
            <div className="flex items-start gap-6">
              {/* Current Logo */}
              <div
                className="w-32 h-32 rounded-xl border-2 border-dashed flex items-center justify-center overflow-hidden"
                style={{ borderColor: 'var(--av-border-strong)' }}
              >
                {branding.logo_url ? (
                  <img src={branding.logo_url} alt="Logo" className="w-full h-full object-contain p-2" />
                ) : (
                  <div
                    className="w-16 h-16 rounded-xl flex items-center justify-center font-bold text-2xl"
                    style={{ background: `linear-gradient(135deg, ${branding.primary_color}, ${branding.accent_color})`, color: branding.text_color }}
                  >
                    {branding.custom_name?.charAt(0) || 'A'}
                  </div>
                )}
              </div>

              {/* Upload */}
              <div className="flex-1">
                <label className="flex items-center justify-center gap-2 px-6 py-3 rounded-xl avenize-gradient text-[var(--av-action-text)] cursor-pointer hover:opacity-90 transition">
                  <Upload size={16} />
                  {uploading ? 'Uploading...' : 'Upload Logo'}
                  <input
                    type="file"
                    accept="image/*"
                    onChange={(e) => handleLogoUpload(e, 'logo')}
                    disabled={uploading}
                    className="hidden"
                  />
                </label>
                <p className="text-xs text-[var(--av-text)] mt-2">Recommended: 200x200px, PNG or SVG</p>
                <button
                  onClick={() => updateBranding({ logo_url: null })}
                  className="text-xs text-[var(--av-danger)] mt-2 hover:underline"
                >
                  Remove logo
                </button>
              </div>
            </div>
          </div>

          {/* Business Name */}
          <div className="bg-[var(--av-surface)] rounded-2xl border border-[var(--av-border)] p-6">
            <h2 className="text-sm font-medium mb-4">Display Name</h2>
            <div className="space-y-4">
              <div>
                <label className="text-xs text-[var(--av-text)] block mb-1">Custom Name</label>
                <input
                  value={branding.custom_name || ''}
                  onChange={(e) => updateBranding({ custom_name: e.target.value || null })}
                  placeholder="Avenize"
                  className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)]"
                />
                <p className="text-xs text-[var(--av-text)] mt-1">Replace "Avenize" in the sidebar</p>
              </div>
              <div>
                <label className="text-xs text-[var(--av-text)] block mb-1">Tagline</label>
                <input
                  value={branding.custom_tagline || ''}
                  onChange={(e) => updateBranding({ custom_tagline: e.target.value || null })}
                  placeholder="Your Business OS"
                  className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)]"
                />
              </div>
            </div>
          </div>
        </div>
      )}

      {/* SOCIAL TAB */}
      {activeTab === 'social' && (
        <div className="bg-[var(--av-surface)] rounded-2xl border border-[var(--av-border)] p-6">
          <h2 className="text-sm font-medium mb-4">Social Links</h2>
          <p className="text-xs text-[var(--av-text)] mb-6">These appear in your public profile and footer</p>
          <div className="space-y-4">
            {[
              { key: 'website_url', label: 'Website', placeholder: 'https://yoursite.com' },
              { key: 'twitter_url', label: 'Twitter / X', placeholder: 'https://twitter.com/yoursite' },
              { key: 'linkedin_url', label: 'LinkedIn', placeholder: 'https://linkedin.com/company/yoursite' },
              { key: 'facebook_url', label: 'Facebook', placeholder: 'https://facebook.com/yoursite' },
              { key: 'instagram_url', label: 'Instagram', placeholder: 'https://instagram.com/yoursite' },
            ].map((field) => (
              <div key={field.key}>
                <label className="text-xs text-[var(--av-text)] block mb-1">{field.label}</label>
                <input
                  value={(branding as any)[field.key] || ''}
                  onChange={(e) => updateBranding({ [field.key]: e.target.value || null })}
                  placeholder={field.placeholder}
                  className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)]"
                />
              </div>
            ))}
          </div>
        </div>
      )}
    </div>
  )
}
