import { createContext, useContext, useState, useEffect, useCallback, ReactNode, useRef } from 'react'
import { supabase } from './supabase'
import { useAuth } from './AuthContext'

export type Branding = {
  brand_name: string | null
  tagline: string | null
  custom_name: string | null
  custom_tagline: string | null
  logo_url: string | null
  logo_dark_url: string | null
  favicon_url: string | null
  og_image_url: string | null
  primary_color: string
  accent_color: string
  background_color: string
  surface_color: string
  text_color: string
  dark_primary_color: string
  dark_accent_color: string
  dark_background_color: string
  dark_surface_color: string
  dark_text_color: string
  theme_mode: 'light' | 'dark' | 'system'
  border_radius: 'none' | 'sm' | 'md' | 'lg' | 'xl' | '2xl'
  font_family: string
  button_style: string
  website: string | null
  phone: string | null
  email: string | null
  address: string | null
  social_links: { linkedin?: string; twitter?: string; facebook?: string; instagram?: string; youtube?: string }
}

const DEFAULT_BRANDING: Branding = {
  brand_name: null, tagline: null, custom_name: null, custom_tagline: null,
  logo_url: null, logo_dark_url: null, favicon_url: null, og_image_url: null,
  primary_color: 'rgb(23, 29, 32)', accent_color: 'rgb(198, 243, 106)',
  background_color: 'rgb(244, 246, 241)', surface_color: 'rgb(255, 255, 255)', text_color: 'rgb(23, 29, 32)',
  dark_primary_color: 'rgb(198, 243, 106)', dark_accent_color: 'rgb(198, 243, 106)', dark_background_color: 'rgb(18, 23, 25)', dark_surface_color: 'rgb(27, 34, 36)', dark_text_color: 'rgb(244, 246, 241)',
  theme_mode: 'system', border_radius: 'lg', font_family: 'Hanken Grotesk Variable', button_style: 'rounded',
  website: null, phone: null, email: null, address: null, social_links: {},
}

type BrandingContextType = { branding: Branding; loading: boolean; saving: boolean; error: string | null; updateBranding: (updates: Partial<Branding>) => Promise<void>; uploadLogo: (file: File, type: 'logo' | 'logo_dark' | 'favicon') => Promise<string | null>; resetBranding: () => Promise<void>; saveBranding: () => Promise<void> }
type Timeout = ReturnType<typeof setTimeout>
const BrandingContext = createContext<BrandingContextType | undefined>(undefined)

function contrastTextColor(color: string): string {
  const hex = color.trim().match(/^#([0-9a-f]{3}|[0-9a-f]{6})$/i)
  const rgb = color.match(/rgba?\(\s*(\d+(?:\.\d+)?)\s*,\s*(\d+(?:\.\d+)?)\s*,\s*(\d+(?:\.\d+)?)/i)
  let channels: number[] | null = null
  if (hex) {
    const value = hex[1].length === 3 ? hex[1].split('').map((part) => part + part).join('') : hex[1]
    channels = [0, 2, 4].map((offset) => parseInt(value.slice(offset, offset + 2), 16))
  } else if (rgb) {
    channels = [Number(rgb[1]), Number(rgb[2]), Number(rgb[3])]
  }
  if (!channels || channels.some((channel) => !Number.isFinite(channel))) return '#FFFFFF'
  const linear = channels.map((channel) => {
    const normalized = Math.max(0, Math.min(255, channel)) / 255
    return normalized <= 0.04045 ? normalized / 12.92 : ((normalized + 0.055) / 1.055) ** 2.4
  })
  const luminance = 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
  return luminance > 0.179 ? '#171D20' : '#FFFFFF'
}

function setThemeVariables(branding: Branding) {
  const root = document.documentElement
  const dark = branding.theme_mode === 'dark' ||
    (branding.theme_mode === 'system' && window.matchMedia('(prefers-color-scheme: dark)').matches)

  // Tenant colours remain available for explicitly branded exports and
  // customer-facing assets; they must never replace Avenize's product identity.
  root.style.setProperty('--av-tenant-primary', branding.primary_color)
  root.style.setProperty('--av-tenant-accent', branding.accent_color)
  root.style.setProperty('--av-tenant-background', branding.background_color)
  root.style.setProperty('--av-tenant-surface', branding.surface_color)
  root.style.setProperty('--av-tenant-text', branding.text_color)
  root.style.setProperty('--av-tenant-dark-primary', branding.dark_primary_color)
  root.style.setProperty('--av-tenant-dark-accent', branding.dark_accent_color)
  root.style.setProperty('--av-tenant-dark-background', branding.dark_background_color)
  root.style.setProperty('--av-tenant-dark-surface', branding.dark_surface_color)
  root.style.setProperty('--av-tenant-dark-text', branding.dark_text_color)

  // Canonical product tokens are invariant across tenant branding choices.
  const palette = dark ? {
    primary: '#C6F36A', primaryHover: '#D5FA8D', primaryActive: '#B8E95A',
    actionText: '#171D20', primarySoft: 'rgba(198,243,106,.14)',
    surface: '#171D20', surface2: '#20282B', surface3: '#2A3437',
    surfaceElevated: '#20282B', background: '#111719',
    text: '#F4F6F1', textSecondary: '#D2D9D2', textMuted: '#A7B1AA',
    textDisabled: '#77827B', border: '#354044', borderStrong: '#52605A',
  } : {
    primary: '#171D20', primaryHover: '#101416', primaryActive: '#101416',
    actionText: '#FFFFFF', primarySoft: 'rgba(23,29,32,.08)',
    surface: '#FFFFFF', surface2: '#F4F6F1', surface3: '#E7EBE2',
    surfaceElevated: '#FFFFFF', background: '#F4F6F1',
    text: '#171D20', textSecondary: '#454D4D', textMuted: '#68716C',
    textDisabled: '#A1A1AA', border: '#E7EBE2', borderStrong: '#C7D0C3',
  }

  root.style.setProperty('--av-primary', palette.primary)
  root.style.setProperty('--av-primary-hover', palette.primaryHover)
  root.style.setProperty('--av-primary-active', palette.primaryActive)
  root.style.setProperty('--av-primary-soft', palette.primarySoft)
  root.style.setProperty('--av-primary-soft-hover', dark ? 'rgba(198,243,106,.12)' : 'rgba(23,29,32,.12)')
  root.style.setProperty('--av-primary-subtle', dark ? 'rgba(198,243,106,.08)' : 'rgba(23,29,32,.04)')
  root.style.setProperty('--av-action-text', palette.actionText)
  root.style.setProperty('--av-accent', '#C6F36A')
  root.style.setProperty('--av-accent-soft', 'rgba(198,243,106,.18)')
  root.style.setProperty('--av-surface', palette.surface)
  root.style.setProperty('--av-surface-2', palette.surface2)
  root.style.setProperty('--av-surface-3', palette.surface3)
  root.style.setProperty('--av-surface-muted', palette.surface2)
  root.style.setProperty('--av-surface-elevated', palette.surfaceElevated)
  root.style.setProperty('--av-home-bg', palette.background)
  root.style.setProperty('--av-bg', palette.background)
  root.style.setProperty('--av-background', palette.background)
  root.style.setProperty('--av-text', palette.text)
  root.style.setProperty('--av-text-primary', palette.text)
  root.style.setProperty('--av-text-secondary', palette.textSecondary)
  root.style.setProperty('--av-text-muted', palette.textMuted)
  root.style.setProperty('--av-text-disabled', palette.textDisabled)
  root.style.setProperty('--av-border', palette.border)
  root.style.setProperty('--av-border-strong', palette.borderStrong)
  root.style.setProperty('--av-on-primary', palette.actionText)
  root.style.setProperty('--av-primary-contrast', palette.actionText)

  // Legacy aliases are also fixed to the Avenize product palette. Tenant colours
  // remain isolated under --av-tenant-* and cannot flow into app chrome.
  root.style.setProperty('--avenize-primary', palette.primary)
  root.style.setProperty('--avenize-accent', '#C6F36A')
  root.style.setProperty('--avenize-bg', palette.background)
  root.style.setProperty('--avenize-background', palette.background)
  root.style.setProperty('--avenize-surface', palette.surface)
  root.style.setProperty('--avenize-offwhite', palette.background)
  root.style.setProperty('--avenize-accent-start', palette.primary)
  root.style.setProperty('--avenize-accent-end', '#C6F36A')
  root.style.setProperty('--avenize-text', palette.text)
  root.style.setProperty('--avenize-on-primary', palette.actionText)
  root.style.setProperty('--av-gradient', 'none')
  root.style.setProperty('--av-atmosphere', 'none')
  root.style.setProperty('--av-font-sans', '"Hanken Grotesk Variable", ui-sans-serif, system-ui, sans-serif')
  root.style.setProperty('--av-font-numeric', '"Hanken Grotesk Variable", ui-sans-serif, system-ui, sans-serif')
  root.style.setProperty('--av-font-family', '"Hanken Grotesk Variable", ui-sans-serif, system-ui, sans-serif')

  if (branding.border_radius) root.style.setProperty('--av-radius-md', { none: '0px', sm: '0.375rem', md: '0.5rem', lg: '0.75rem', xl: '1rem', '2xl': '1.25rem' }[branding.border_radius])

  root.dataset.brandTheme = branding.theme_mode
  root.dataset.theme = branding.theme_mode
  root.classList.toggle('dark', dark)
}

export function BrandingProvider({ children }: { children: ReactNode }) {
  const { staff } = useAuth(); const [branding, setBranding] = useState<Branding>(DEFAULT_BRANDING); const [loading, setLoading] = useState(true); const [saving, setSaving] = useState(false); const [error, setError] = useState<string | null>(null); const saveTimeoutRef = useRef<Timeout | null>(null); const saveQueueRef = useRef<Promise<void>>(Promise.resolve()); const businessIdRef = useRef<string | null>(null); const brandingRef = useRef<Branding>(DEFAULT_BRANDING)
  useEffect(() => { let mounted = true; const loadBranding = async () => { if (saveTimeoutRef.current) { clearTimeout(saveTimeoutRef.current); saveTimeoutRef.current = null }; businessIdRef.current = staff?.business_id ?? null; brandingRef.current = DEFAULT_BRANDING; setBranding(DEFAULT_BRANDING); setError(null); if (!staff?.business_id) { if (mounted) setLoading(false); return }; setLoading(true); try { const { data, error } = await supabase.from('business_branding').select('*').eq('business_id', staff.business_id).maybeSingle(); if (error && !['PGRST116','404','406'].includes(error.code || '')) console.warn('Branding not available:', error.message); if (!mounted) return; let nextBranding = DEFAULT_BRANDING; if (data) { let socialLinks = data.social_links; if (typeof socialLinks === 'string') { try { socialLinks = JSON.parse(socialLinks) } catch { socialLinks = {} } }; nextBranding = { ...DEFAULT_BRANDING, ...data, social_links: socialLinks || {} } }; brandingRef.current = nextBranding; setBranding(nextBranding) } catch (err) { if (mounted) setError('Failed to load branding'); console.error('Error loading branding:', err) } finally { if (mounted) setLoading(false) } }; void loadBranding(); return () => { mounted = false } }, [staff?.business_id])
  useEffect(() => { if (loading || typeof window === 'undefined') return; setThemeVariables(branding); const media = window.matchMedia('(prefers-color-scheme: dark)'); const onChange = () => { if (branding.theme_mode === 'system') setThemeVariables(branding) }; media.addEventListener?.('change', onChange); if (branding.favicon_url) { let favicon = document.querySelector<HTMLLinkElement>("link[rel='icon']"); if (!favicon) { favicon = document.createElement('link'); favicon.rel = 'icon'; document.head.appendChild(favicon) }; favicon.href = branding.favicon_url }; return () => media.removeEventListener?.('change', onChange) }, [branding, loading])
  const saveBranding = useCallback(async () => { const businessId = businessIdRef.current; if (!businessId) return; const snapshot = brandingRef.current; const write = saveQueueRef.current.catch(() => undefined).then(async () => { setSaving(true); setError(null); try { const { error } = await supabase.from('business_branding').upsert({ business_id: businessId, ...snapshot, updated_at: new Date().toISOString() }); if (error) { console.error('Error saving branding:', error); setError('Failed to save branding') } } catch (err) { console.error('Error saving branding:', err); setError('Failed to save branding') } finally { setSaving(false) } }); saveQueueRef.current = write; await write }, [])
  const updateBranding = useCallback(async (updates: Partial<Branding>) => { const nextBranding = { ...brandingRef.current, ...updates }; brandingRef.current = nextBranding; setBranding(nextBranding); if (saveTimeoutRef.current) clearTimeout(saveTimeoutRef.current); saveTimeoutRef.current = setTimeout(() => { saveTimeoutRef.current = null; void saveBranding() }, 500) }, [saveBranding])
  const uploadLogo = useCallback(async (file: File, type: 'logo' | 'logo_dark' | 'favicon'): Promise<string | null> => {
    const businessId = businessIdRef.current
    if (!businessId) return null
    const rules = type === 'favicon' ? { maxBytes: 1 * 1024 * 1024, mimes: new Set(['image/png','image/x-icon','image/vnd.microsoft.icon']) } : { maxBytes: 5 * 1024 * 1024, mimes: new Set(['image/png','image/jpeg','image/webp']) }
    if (file.size <= 0 || file.size > rules.maxBytes || !rules.mimes.has(file.type)) { setError(type === 'favicon' ? 'Favicon must be a supported image under 1 MB.' : 'Logo must be PNG, JPEG or WebP under 5 MB.'); return null }
    try {
      const ext = file.type === 'image/jpeg' ? 'jpg' : file.type === 'image/webp' ? 'webp' : file.type.includes('icon') ? 'ico' : 'png'
      const fileName = `${businessId}/${type}/${crypto.randomUUID()}.${ext}`
      const { error } = await supabase.storage.from('brand-assets').upload(fileName, file, { cacheControl: '3600', upsert: false, contentType: file.type })
      if (error) { console.error('Error uploading logo:', error); return null }
      const { data: urlData } = supabase.storage.from('brand-assets').getPublicUrl(fileName)
      // The upload can outlive a workspace switch. Never attach an asset from
      // the previous business to the newly active business.
      if (businessIdRef.current !== businessId) { setError('Workspace changed during upload. Please upload the asset again.'); return null }
      const fieldMap = { logo: 'logo_url', logo_dark: 'logo_dark_url', favicon: 'favicon_url' } as const
      await updateBranding({ [fieldMap[type]]: urlData.publicUrl })
      return urlData.publicUrl
    } catch (err) { console.error('Error uploading logo:', err); return null }
  }, [updateBranding])
  const resetBranding = useCallback(async () => { const businessId = businessIdRef.current; if (saveTimeoutRef.current) { clearTimeout(saveTimeoutRef.current); saveTimeoutRef.current = null }; brandingRef.current = DEFAULT_BRANDING; setBranding(DEFAULT_BRANDING); if (businessId) {
    // Supabase resolves with { error }; the try/catch that used to be here could
    // never fire, so a failed delete left the stored branding in place while the
    // UI showed the defaults — it reappeared on the next load.
    // Serialize reset after any already-started save so a late upsert cannot
    // recreate the row after the reset deletion completes.
    const deletion = saveQueueRef.current.catch(() => undefined).then(async () => {
      const { error: resetError } = await supabase.from('business_branding').delete().eq('business_id', businessId)
      if (resetError) { console.error('Error resetting branding:', resetError); throw resetError }
    })
    saveQueueRef.current = deletion
    await deletion
  } }, [])
  return <BrandingContext.Provider value={{ branding, loading, saving, error, updateBranding, uploadLogo, resetBranding, saveBranding }}>{children}</BrandingContext.Provider>
}
export function useBranding() { const context = useContext(BrandingContext); if (!context) throw new Error('useBranding must be used within BrandingProvider'); return context }
