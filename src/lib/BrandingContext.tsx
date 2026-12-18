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
  primary_color: 'rgb(6, 74, 143)', accent_color: 'rgb(22, 138, 85)',
  background_color: 'rgb(247, 249, 252)', surface_color: 'rgb(255, 255, 255)', text_color: 'rgb(17, 24, 39)',
  dark_primary_color: 'rgb(96, 165, 250)', dark_accent_color: 'rgb(74, 222, 128)', dark_background_color: 'rgb(11, 18, 32)', dark_surface_color: 'rgb(17, 24, 39)', dark_text_color: 'rgb(248, 250, 252)',
  theme_mode: 'system', border_radius: 'lg', font_family: 'default', button_style: 'rounded',
  website: null, phone: null, email: null, address: null, social_links: {},
}

type BrandingContextType = { branding: Branding; loading: boolean; saving: boolean; error: string | null; updateBranding: (updates: Partial<Branding>) => Promise<void>; uploadLogo: (file: File, type: 'logo' | 'logo_dark' | 'favicon') => Promise<string | null>; resetBranding: () => Promise<void>; saveBranding: () => Promise<void> }
type Timeout = ReturnType<typeof setTimeout>
const BrandingContext = createContext<BrandingContextType | undefined>(undefined)

type BrandThemeInput = Pick<
  Branding,
  | 'theme_mode'
  | 'primary_color'
  | 'accent_color'
  | 'background_color'
  | 'surface_color'
  | 'text_color'
  | 'dark_primary_color'
  | 'dark_accent_color'
  | 'dark_background_color'
  | 'dark_surface_color'
  | 'dark_text_color'
>

export function resolveBrandThemeTokens(branding: BrandThemeInput, systemPrefersDark: boolean) {
  const dark = branding.theme_mode === 'dark' || (branding.theme_mode === 'system' && systemPrefersDark)
  const primary = dark ? branding.dark_primary_color : branding.primary_color
  const accent = dark ? branding.dark_accent_color : branding.accent_color
  const background = dark ? branding.dark_background_color : branding.background_color
  const surface = dark ? branding.dark_surface_color : branding.surface_color
  const text = dark ? branding.dark_text_color : branding.text_color

  return {
    dark,
    primary,
    accent,
    background,
    surface,
    text,
    onPrimary: getReadableForeground(primary, dark),
    primarySoft: `color-mix(in srgb, ${primary} 10%, transparent)`,
    primarySubtle: `color-mix(in srgb, ${primary} 5%, transparent)`,
    accentSoft: `color-mix(in srgb, ${accent} 10%, transparent)`,
    border: `color-mix(in srgb, ${text} 20%, transparent)`,
    borderStrong: `color-mix(in srgb, ${text} 32%, transparent)`,
    textSecondary: `color-mix(in srgb, ${text} 72%, transparent)`,
    textMuted: `color-mix(in srgb, ${text} 52%, transparent)`,
  }
}

function getReadableForeground(color: string, dark: boolean): string {
  const rgb = parseColor(color)
  if (!rgb) return dark ? '#FFFFFF' : '#111111'
  const [r, g, b] = rgb.map((channel) => {
    const value = channel / 255
    return value <= 0.04045 ? value / 12.92 : ((value + 0.055) / 1.055) ** 2.4
  })
  const luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
  return luminance > 0.179 ? '#111111' : '#FFFFFF'
}

function parseColor(color: string): [number, number, number] | null {
  const hex = color.trim().match(/^#([0-9a-f]{3}|[0-9a-f]{6})$/i)
  if (hex) {
    const value = hex[1].length === 3
      ? hex[1].split('').map((part) => part + part).join('')
      : hex[1]
    return [0, 2, 4].map((index) => Number.parseInt(value.slice(index, index + 2), 16)) as [number, number, number]
  }
  const rgb = color.match(/^rgba?\(\s*(\d+(?:\.\d+)?)\s*,\s*(\d+(?:\.\d+)?)\s*,\s*(\d+(?:\.\d+)?)/i)
  if (rgb) return [Number(rgb[1]), Number(rgb[2]), Number(rgb[3])]
  return null
}

function setThemeVariables(branding: Branding) {
  const root = document.documentElement
  const theme = resolveBrandThemeTokens(branding, window.matchMedia('(prefers-color-scheme: dark)').matches)

  // One semantic theme contract. Every surface alias used by the app is set
  // together so a dark background can never be paired with light text/surfaces.
  const variables: Record<string, string> = {
    '--av-primary': theme.primary,
    '--av-primary-hover': theme.primary,
    '--av-primary-active': theme.primary,
    '--av-primary-soft': theme.primarySoft,
    '--av-primary-subtle': theme.primarySubtle,
    '--av-on-primary': theme.onPrimary,
    '--av-primary-contrast': theme.onPrimary,
    '--av-accent': theme.accent,
    '--av-accent-soft': theme.accentSoft,
    '--av-bg': theme.background,
    '--av-background': theme.background,
    '--av-home-bg': theme.background,
    '--av-surface': theme.surface,
    '--av-surface-2': theme.surface,
    '--av-surface-3': theme.background,
    '--av-surface-muted': theme.background,
    '--av-surface-elevated': theme.surface,
    '--av-text': theme.text,
    '--av-text-primary': theme.text,
    '--av-text-secondary': theme.textSecondary,
    '--av-text-muted': theme.textMuted,
    '--av-text-disabled': theme.textMuted,
    '--av-border': theme.border,
    '--av-border-strong': theme.borderStrong,
    '--av-glass-bg': theme.surface,
    '--av-glass-bg-strong': theme.surface,
    '--av-glass-border': theme.border,
    '--av-wordmark-color': theme.text,
    '--avenize-primary': theme.primary,
    '--avenize-accent': theme.accent,
    '--avenize-bg': theme.background,
    '--avenize-background': theme.background,
    '--avenize-offwhite': theme.background,
    '--avenize-accent-start': theme.primary,
    '--avenize-accent-end': theme.accent,
    '--avenize-text': theme.text,
  }
  Object.entries(variables).forEach(([name, value]) => root.style.setProperty(name, value))

  if (branding.border_radius) root.style.setProperty('--av-radius-md', { none: '0px', sm: '0.375rem', md: '0.5rem', lg: '0.75rem', xl: '1rem', '2xl': '1.25rem' }[branding.border_radius])
  if (branding.font_family && branding.font_family !== 'default') root.style.setProperty('--av-font-family', branding.font_family)
  else root.style.removeProperty('--av-font-family')

  root.dataset.brandTheme = branding.theme_mode
  root.dataset.theme = theme.dark ? 'dark' : 'light'
  root.classList.toggle('dark', theme.dark)
}

export function BrandingProvider({ children }: { children: ReactNode }) {
  const { staff } = useAuth(); const [branding, setBranding] = useState<Branding>(DEFAULT_BRANDING); const [loading, setLoading] = useState(true); const [saving, setSaving] = useState(false); const [error, setError] = useState<string | null>(null); const saveTimeoutRef = useRef<Timeout | null>(null); const businessIdRef = useRef<string | null>(null)
  useEffect(() => { let mounted = true; const loadBranding = async () => { if (!staff?.business_id) { if (mounted) setLoading(false); return }; businessIdRef.current = staff.business_id; setLoading(true); try { const { data, error } = await supabase.from('business_branding').select('*').eq('business_id', staff.business_id).maybeSingle(); if (error && !['PGRST116','404','406'].includes(error.code || '')) console.warn('Branding not available:', error.message); if (!mounted) return; if (data) { let socialLinks = data.social_links; if (typeof socialLinks === 'string') { try { socialLinks = JSON.parse(socialLinks) } catch { socialLinks = {} } }; setBranding({ ...DEFAULT_BRANDING, ...data, social_links: socialLinks || {} }) } else setBranding(DEFAULT_BRANDING) } catch (err) { if (mounted) setError('Failed to load branding'); console.error('Error loading branding:', err) } finally { if (mounted) setLoading(false) } }; void loadBranding(); return () => { mounted = false } }, [staff?.business_id])
  useEffect(() => { if (loading || typeof window === 'undefined') return; setThemeVariables(branding); const media = window.matchMedia('(prefers-color-scheme: dark)'); const onChange = () => { if (branding.theme_mode === 'system') setThemeVariables(branding) }; media.addEventListener?.('change', onChange); if (branding.favicon_url) { let favicon = document.querySelector<HTMLLinkElement>("link[rel='icon']"); if (!favicon) { favicon = document.createElement('link'); favicon.rel = 'icon'; document.head.appendChild(favicon) }; favicon.href = branding.favicon_url }; return () => media.removeEventListener?.('change', onChange) }, [branding, loading])
  const saveBranding = useCallback(async () => { if (!businessIdRef.current) return; setSaving(true); setError(null); try { const { error } = await supabase.from('business_branding').upsert({ business_id: businessIdRef.current, ...branding, updated_at: new Date().toISOString() }); if (error) { console.error('Error saving branding:', error); setError('Failed to save branding') } } catch (err) { console.error('Error saving branding:', err); setError('Failed to save branding') } finally { setSaving(false) } }, [branding])
  const updateBranding = useCallback(async (updates: Partial<Branding>) => { setBranding(prev => ({ ...prev, ...updates })); if (saveTimeoutRef.current) clearTimeout(saveTimeoutRef.current); saveTimeoutRef.current = setTimeout(() => { void saveBranding() }, 500) }, [saveBranding])
  const uploadLogo = useCallback(async (file: File, type: 'logo' | 'logo_dark' | 'favicon'): Promise<string | null> => {
    if (!businessIdRef.current) return null
    const rules = type === 'favicon' ? { maxBytes: 1 * 1024 * 1024, mimes: new Set(['image/png','image/x-icon','image/vnd.microsoft.icon']) } : { maxBytes: 5 * 1024 * 1024, mimes: new Set(['image/png','image/jpeg','image/webp']) }
    if (file.size <= 0 || file.size > rules.maxBytes || !rules.mimes.has(file.type)) { setError(type === 'favicon' ? 'Favicon must be a supported image under 1 MB.' : 'Logo must be PNG, JPEG or WebP under 5 MB.'); return null }
    try {
      const ext = file.type === 'image/jpeg' ? 'jpg' : file.type === 'image/webp' ? 'webp' : file.type.includes('icon') ? 'ico' : 'png'
      const fileName = `${businessIdRef.current}/${type}/${crypto.randomUUID()}.${ext}`
      const { error } = await supabase.storage.from('brand-assets').upload(fileName, file, { cacheControl: '3600', upsert: false, contentType: file.type })
      if (error) { console.error('Error uploading logo:', error); return null }
      const { data: urlData } = supabase.storage.from('brand-assets').getPublicUrl(fileName); const fieldMap = { logo: 'logo_url', logo_dark: 'logo_dark_url', favicon: 'favicon_url' } as const; await updateBranding({ [fieldMap[type]]: urlData.publicUrl }); return urlData.publicUrl
    } catch (err) { console.error('Error uploading logo:', err); return null }
  }, [updateBranding])
  const resetBranding = useCallback(async () => { setBranding(DEFAULT_BRANDING); if (businessIdRef.current) {
    // Supabase resolves with { error }; the try/catch that used to be here could
    // never fire, so a failed delete left the stored branding in place while the
    // UI showed the defaults — it reappeared on the next load.
    const { error: resetError } = await supabase.from('business_branding').delete().eq('business_id', businessIdRef.current)
    if (resetError) { console.error('Error resetting branding:', resetError); throw resetError }
  } }, [])
  return <BrandingContext.Provider value={{ branding, loading, saving, error, updateBranding, uploadLogo, resetBranding, saveBranding }}>{children}</BrandingContext.Provider>
}
export function useBranding() { const context = useContext(BrandingContext); if (!context) throw new Error('useBranding must be used within BrandingProvider'); return context }
