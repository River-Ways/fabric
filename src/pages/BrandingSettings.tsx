import { useState } from 'react'
import { useBranding } from '../lib/BrandingContext'
import { useAppearance } from '../lib/AppearanceContext'
import { useToast } from '../components/Toast'
import {
  Palette, Upload, Image, Globe, RotateCcw, Layout, Moon, Sun, Monitor
} from 'lucide-react'

const PRESET_THEMES = [
  { name: 'Avenize identity', primary: '#08070C', accent: '#C9FA00', label: 'avenize identity' },
  { name: 'Ocean Blue', primary: '#0EA5E9', accent: '#06B6D4', label: 'Ocean' },
  { name: 'Forest Green', primary: '#10B981', accent: '#34D399', label: 'Nature' },
  { name: 'Sunset Orange', primary: '#F97316', accent: '#FBBF24', label: 'Warm' },
  { name: 'Rose Pink', primary: '#71717A', accent: '#52525B', label: 'Creative' },
  { name: 'Graphite', primary: '#3F3F46', accent: '#71717A', label: 'Neutral' },
]

const FONT_OPTIONS = [
  { value: 'default', label: 'System Default (Inter)' },
  { value: 'inter', label: 'Inter' },
  { value: 'poppins', label: 'Poppins' },
  { value: 'roboto', label: 'Roboto' },
]

const RADIUS_OPTIONS = [
  { value: 'none', label: 'None' },
  { value: 'sm', label: 'Small' },
  { value: 'md', label: 'Medium' },
  { value: 'lg', label: 'Large' },
  { value: 'xl', label: 'Extra Large' },
  { value: '2xl', label: 'Round' },
]

export default function BrandingSettings() {
  const { branding, loading, updateBranding, uploadLogo, resetBranding } = useBranding()
  const { appearance, setAppearance } = useAppearance()
  const { showToast } = useToast()
  const [uploading, setUploading] = useState(false)
  const [activeTab, setActiveTab] = useState<'colors' | 'logo' | 'theme' | 'social'>('colors')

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
        <div className="h-8 bg-black/10 rounded w-48" />
        <div className="h-64 bg-black/10 rounded" />
      </div>
    )
  }

  return (
    <div className="pb-20">
      <div className="flex items-center justify-between mb-6">
        <div>
          <h1 className="text-xl font-medium text-black">Branding</h1>
          <p className="text-sm text-black mt-0.5">Customize how your business appears</p>
        </div>
        <button
          onClick={handleReset}
          className="flex items-center gap-2 px-3 py-2 rounded-lg border border-black/10 text-sm hover:bg-black/10"
        >
          <RotateCcw size={14} />
          Reset
        </button>
      </div>

      {/* Tabs */}
      <div className="flex gap-1 bg-white rounded-xl p-1 border border-black/[0.06] mb-6 w-fit">
        {[
          { id: 'colors', label: 'Colors', icon: Palette },
          { id: 'logo', label: 'Logo', icon: Image },
          { id: 'theme', label: 'Theme', icon: Layout },
          { id: 'social', label: 'Social Links', icon: Globe },
        ].map((tab) => {
          const Icon = tab.icon
          return (
            <button
              key={tab.id}
              onClick={() => setActiveTab(tab.id as typeof activeTab)}
              className={`flex items-center gap-1.5 px-4 py-2 rounded-lg text-sm font-medium transition ${
                activeTab === tab.id
                  ? 'avenize-gradient text-white'
                  : 'text-black hover:text-black'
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
          <div className="bg-white rounded-2xl border border-black/[0.06] p-6">
            <h2 className="text-sm font-medium mb-1">Workspace accent</h2>
            <p className="text-xs text-[var(--av-text-muted)] mb-4">Your workspace's own colour. It never replaces the avenize identity.</p>
            <div className="grid grid-cols-2 md:grid-cols-3 gap-3">
              {PRESET_THEMES.map((theme) => (
                <button
                  key={theme.name}
                  onClick={() => updateBranding({ primary_color: theme.primary, accent_color: theme.accent })}
                  className={`p-4 rounded-xl border-2 transition ${
                    branding.primary_color === theme.primary
                      ? 'border-[var(--av-primary)]'
                      : 'border-transparent bg-black/[0.02]'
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
          <div className="bg-white rounded-2xl border border-black/[0.06] p-6">
            <h2 className="text-sm font-medium mb-4">Custom Colors</h2>
            <div className="grid md:grid-cols-2 gap-4">
              <div>
                <label className="text-xs text-black block mb-1">Primary Color</label>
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
                <p className="text-xs text-black mt-1">Used for buttons, links, highlights</p>
              </div>

              <div>
                <label className="text-xs text-black block mb-1">Accent Color</label>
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
                <p className="text-xs text-black mt-1">Used for secondary actions, badges</p>
              </div>

              <div>
                <label className="text-xs text-black block mb-1">Background</label>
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
                <label className="text-xs text-black block mb-1">Surface</label>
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
          <div className="bg-white rounded-2xl border border-black/[0.06] p-6">
            <h2 className="text-sm font-medium mb-4">Dark Mode Colors</h2>
            <div className="grid md:grid-cols-2 gap-4">
              <div>
                <label className="text-xs text-black block mb-1">Primary (Dark)</label>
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
                <label className="text-xs text-black block mb-1">Background (Dark)</label>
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
          <div className="bg-white rounded-2xl border border-black/[0.06] p-6">
            <h2 className="text-sm font-medium mb-4">Preview</h2>
            <div
              className="rounded-xl p-6 border border-black/[0.06]"
              style={{ backgroundColor: branding.background_color }}
            >
              <div
                className="rounded-xl p-4 shadow-sm"
                style={{ backgroundColor: branding.surface_color }}
              >
                <div className="flex items-center gap-3 mb-4">
                  <div
                    className="w-10 h-10 rounded-lg flex items-center justify-center text-white font-bold"
                    style={{ background: `linear-gradient(135deg, ${branding.primary_color}, ${branding.accent_color})` }}
                  >
                    A
                  </div>
                  <div>
                    <p className="font-medium" style={{ color: branding.text_color }}>
                      {branding.custom_name || 'avenize'}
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
                  className="inline-block px-4 py-2 rounded-lg text-white text-sm font-medium mr-2"
                  style={{ background: `linear-gradient(135deg, ${branding.primary_color}, ${branding.accent_color})` }}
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
          <div className="bg-white rounded-2xl border border-black/[0.06] p-6">
            <h2 className="text-sm font-medium mb-4">Logo</h2>
            <div className="flex items-start gap-6">
              {/* Current Logo */}
              <div
                className="w-32 h-32 rounded-xl border-2 border-dashed flex items-center justify-center overflow-hidden"
                style={{ borderColor: 'var(--av-text)' }}
              >
                {branding.logo_url ? (
                  <img src={branding.logo_url} alt="Logo" className="w-full h-full object-contain p-2" />
                ) : (
                  <div
                    className="w-16 h-16 rounded-xl flex items-center justify-center text-white font-bold text-2xl"
                    style={{ background: `linear-gradient(135deg, ${branding.primary_color}, ${branding.accent_color})` }}
                  >
                    {branding.custom_name?.charAt(0) || 'A'}
                  </div>
                )}
              </div>

              {/* Upload */}
              <div className="flex-1">
                <label className="flex items-center justify-center gap-2 px-6 py-3 rounded-xl avenize-gradient text-white cursor-pointer hover:opacity-90 transition">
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
                <p className="text-xs text-black mt-2">Recommended: 200x200px, PNG or SVG</p>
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
          <div className="bg-white rounded-2xl border border-black/[0.06] p-6">
            <h2 className="text-sm font-medium mb-4">Display Name</h2>
            <div className="space-y-4">
              <div>
                <label className="text-xs text-black block mb-1">Custom Name</label>
                <input
                  value={branding.custom_name || ''}
                  onChange={(e) => updateBranding({ custom_name: e.target.value || null })}
                  placeholder="avenize"
                  className="w-full px-4 py-3 rounded-xl border border-black/10"
                />
                <p className="text-xs text-black mt-1">Replace "avenize" in the sidebar</p>
              </div>
              <div>
                <label className="text-xs text-black block mb-1">Tagline</label>
                <input
                  value={branding.custom_tagline || ''}
                  onChange={(e) => updateBranding({ custom_tagline: e.target.value || null })}
                  placeholder="Your Business OS"
                  className="w-full px-4 py-3 rounded-xl border border-black/10"
                />
              </div>
            </div>
          </div>
        </div>
      )}

      {/* THEME TAB */}
      {activeTab === 'theme' && (
        <div className="space-y-6">
          {/* Personal appearance — separate from the workspace's brand. */}
          <div className="av-card p-6">
            <h2 className="text-sm font-medium mb-1">Your appearance</h2>
            <p className="text-xs text-[var(--av-text-muted)] mb-4">
              This is your personal preference and follows you across workspaces. It changes
              which approved avenize theme is active — never the brand itself.
            </p>
            <div className="grid grid-cols-3 gap-3">
              {[
                { value: 'light', label: 'Light', icon: Sun },
                { value: 'dark', label: 'Dark', icon: Moon },
                { value: 'system', label: 'System', icon: Monitor },
              ].map((option) => {
                const Icon = option.icon
                const active = appearance === option.value
                return (
                  <button
                    key={option.value}
                    type="button"
                    aria-pressed={active}
                    onClick={() => setAppearance(option.value as 'light' | 'dark' | 'system')}
                    className={`p-4 rounded-xl border-2 transition flex flex-col items-center gap-2 ${
                      active
                        ? 'border-[var(--av-accent)] bg-[var(--av-accent-soft)]'
                        : 'border-[var(--av-border)] bg-[var(--av-surface-2)]'
                    }`}
                  >
                    <Icon size={24} className={active ? 'text-[var(--av-accent)]' : 'text-[var(--av-text-muted)]'} />
                    <span className="text-sm font-medium">{option.label}</span>
                  </button>
                )
              })}
            </div>
          </div>

          {/* Border Radius */}
          <div className="bg-white rounded-2xl border border-black/[0.06] p-6">
            <h2 className="text-sm font-medium mb-4">Corner Radius</h2>
            <div className="grid grid-cols-3 md:grid-cols-6 gap-3">
              {RADIUS_OPTIONS.map((option) => (
                <button
                  key={option.value}
                  onClick={() => updateBranding({ border_radius: option.value as any })}
                  className={`p-3 rounded-xl border-2 transition ${
                    branding.border_radius === option.value
                      ? 'border-[var(--av-primary)]'
                      : 'border-transparent bg-black/[0.02]'
                  }`}
                >
                  <div
                    className="w-8 h-8 mx-auto mb-2 border-2"
                    style={{ borderRadius: option.value === 'none' ? '0' : option.value === 'sm' ? '2px' : option.value === 'md' ? '6px' : option.value === 'lg' ? '8px' : option.value === 'xl' ? '12px' : '16px' }}
                  />
                  <span className="text-xs">{option.label}</span>
                </button>
              ))}
            </div>
          </div>

          {/* Font */}
          <div className="bg-white rounded-2xl border border-black/[0.06] p-6">
            <h2 className="text-sm font-medium mb-4">Font</h2>
            <select
              value={branding.font_family}
              onChange={(e) => updateBranding({ font_family: e.target.value as any })}
              className="w-full px-4 py-3 rounded-xl border border-black/10"
            >
              {FONT_OPTIONS.map((option) => (
                <option key={option.value} value={option.value}>{option.label}</option>
              ))}
            </select>
          </div>
        </div>
      )}

      {/* SOCIAL TAB */}
      {activeTab === 'social' && (
        <div className="bg-white rounded-2xl border border-black/[0.06] p-6">
          <h2 className="text-sm font-medium mb-4">Social Links</h2>
          <p className="text-xs text-black mb-6">These appear in your public profile and footer</p>
          <div className="space-y-4">
            {[
              { key: 'website_url', label: 'Website', placeholder: 'https://yoursite.com' },
              { key: 'twitter_url', label: 'Twitter / X', placeholder: 'https://twitter.com/yoursite' },
              { key: 'linkedin_url', label: 'LinkedIn', placeholder: 'https://linkedin.com/company/yoursite' },
              { key: 'facebook_url', label: 'Facebook', placeholder: 'https://facebook.com/yoursite' },
              { key: 'instagram_url', label: 'Instagram', placeholder: 'https://instagram.com/yoursite' },
            ].map((field) => (
              <div key={field.key}>
                <label className="text-xs text-black block mb-1">{field.label}</label>
                <input
                  value={(branding as any)[field.key] || ''}
                  onChange={(e) => updateBranding({ [field.key]: e.target.value || null })}
                  placeholder={field.placeholder}
                  className="w-full px-4 py-3 rounded-xl border border-black/10"
                />
              </div>
            ))}
          </div>
        </div>
      )}
    </div>
  )
}
