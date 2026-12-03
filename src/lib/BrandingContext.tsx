import { createContext, useContext, useState, useEffect, useCallback, ReactNode, useRef } from 'react'
import { supabase } from './supabase'
import { useAuth } from './AuthContext'

export type AppearancePreferences = {
  theme_mode: 'light' | 'dark' | 'system'
  accent_color: string
  border_radius: 'none' | 'sm' | 'md' | 'lg' | 'xl' | '2xl'
  reduced_motion: boolean
  density: 'comfortable' | 'compact'
}

export const DEFAULT_APPEARANCE: AppearancePreferences = {
  theme_mode: 'system', accent_color: '#C9FA00', border_radius: 'lg', reduced_motion: false, density: 'comfortable',
}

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
  primary_color: '#08070C', accent_color: '#C9FA00',
  background_color: '#F4F6F1', surface_color: '#FFFFFF', text_color: '#08070C',
  dark_primary_color: '#C9FA00', dark_accent_color: '#C9FA00',
  dark_background_color: '#111719', dark_surface_color: '#20282B', dark_text_color: '#F4F6F1',
  theme_mode: 'system', border_radius: 'lg', font_family: 'Hanken Grotesk Variable', button_style: 'rounded',
  website: null, phone: null, email: null, address: null, social_links: {},
}

type BrandingContextType = { branding: Branding; loading: boolean; saving: boolean; error: string | null; updateBranding: (updates: Partial<Branding>) => Promise<void>; uploadLogo: (file: File, type: 'logo' | 'logo_dark' | 'favicon') => Promise<string | null>; resetBranding: () => Promise<void>; saveBranding: () => Promise<void>; appearance: AppearancePreferences; appearanceSaving: boolean; appearanceError: string | null; updateAppearance: (updates: Partial<AppearancePreferences>) => Promise<void> }
type Timeout = ReturnType<typeof setTimeout>
const BrandingContext = createContext<BrandingContextType | undefined>(undefined)

function contrastRatio(foreground: string, background: string): number {
  const luminance = (hex: string) => {
    const channels = hex.slice(1).match(/.{2}/g)?.map((part) => parseInt(part, 16) / 255) || [0, 0, 0]
    const linear = channels.map((channel) => channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4)
    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
  }
  const values = [luminance(foreground), luminance(background)].sort((a, b) => b - a)
  return (values[0] + 0.05) / (values[1] + 0.05)
}

function accessibleAccent(hex: string, background: string): string {
  if (!/^#[0-9a-fA-F]{6}$/.test(hex)) return '#C9FA00'
  if (contrastRatio(hex, background) >= 3) return hex
  const target = background === '#FFFFFF' ? 0 : 255
  const source = [1, 3, 5].map((index) => parseInt(hex.slice(index, index + 2), 16))
  let low = 0
  let high = 1
  let best = source.map((channel) => Math.round(channel))
  for (let iteration = 0; iteration < 18; iteration += 1) {
    const amount = (low + high) / 2
    const candidate = source.map((channel) => Math.round(channel + (target - channel) * amount))
    const candidateHex = '#' + candidate.map((channel) => channel.toString(16).padStart(2, '0')).join('')
    if (contrastRatio(candidateHex, background) >= 3) {
      best = candidate
      high = amount
    } else {
      low = amount
    }
  }
  return '#' + best.map((channel) => channel.toString(16).padStart(2, '0')).join('')
}

function setThemeVariables(branding: Branding, appearance: AppearancePreferences) {
  const root = document.documentElement
  const dark = appearance.theme_mode === 'dark' ||
    (appearance.theme_mode === 'system' && window.matchMedia('(prefers-color-scheme: dark)').matches)

  const accent = accessibleAccent(appearance.accent_color, dark ? '#08070C' : '#FFFFFF')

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
    primary: '#C9FA00', primaryHover: '#D7FF4A', primaryActive: '#B5E000',
    actionText: '#08070C', primarySoft: 'rgba(201,250,0,.14)',
    surface: '#08070C', surface2: '#20282B', surface3: '#2A3437',
    surfaceElevated: '#20282B', background: '#111719',
    text: '#F4F6F1', textSecondary: '#D2D9D2', textMuted: '#A7B1AA',
    textDisabled: '#77827B', border: '#354044', borderStrong: '#52605A',
  } : {
    primary: '#08070C', primaryHover: '#101416', primaryActive: '#101416',
    actionText: '#FFFFFF', primarySoft: 'rgba(23,29,32,.08)',
    surface: '#FFFFFF', surface2: '#F4F6F1', surface3: '#E7EBE2',
    surfaceElevated: '#FFFFFF', background: '#F4F6F1',
    text: '#08070C', textSecondary: '#454D4D', textMuted: '#68716C',
    textDisabled: '#A1A1AA', border: '#E7EBE2', borderStrong: '#C7D0C3',
  }

  root.style.setProperty('--av-primary', palette.primary)
  root.style.setProperty('--av-primary-hover', palette.primaryHover)
  root.style.setProperty('--av-primary-active', palette.primaryActive)
  root.style.setProperty('--av-primary-soft', palette.primarySoft)
  root.style.setProperty('--av-primary-soft-hover', dark ? 'rgba(201,250,0,.12)' : 'rgba(23,29,32,.12)')
  root.style.setProperty('--av-primary-subtle', dark ? 'rgba(201,250,0,.08)' : 'rgba(23,29,32,.04)')
  root.style.setProperty('--av-action-text', palette.actionText)
  root.style.setProperty('--av-accent', accent)
  root.style.setProperty('--av-user-accent', appearance.accent_color)
  root.style.setProperty('--av-accent-soft', `${appearance.accent_color}2E`)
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
  root.style.setProperty('--av-gradient', 'none')
  root.style.setProperty('--av-atmosphere', 'none')
  root.style.setProperty('--av-font-sans', '"Hanken Grotesk Variable", ui-sans-serif, system-ui, sans-serif')
  root.style.setProperty('--av-font-numeric', '"Hanken Grotesk Variable", ui-sans-serif, system-ui, sans-serif')
  root.style.setProperty('--av-font-family', '"Hanken Grotesk Variable", ui-sans-serif, system-ui, sans-serif')

  if (appearance.border_radius) root.style.setProperty('--av-radius-md', { none: '0px', sm: '0.375rem', md: '0.5rem', lg: '0.75rem', xl: '1rem', '2xl': '1.25rem' }[appearance.border_radius])

  root.dataset.brandTheme = appearance.theme_mode
  root.dataset.theme = appearance.theme_mode
  root.dataset.reducedMotion = appearance.reduced_motion ? 'true' : 'false'
  root.dataset.avDensity = appearance.density
  root.classList.toggle('dark', dark)
}

export function BrandingProvider({ children }: { children: ReactNode }) {
  const { staff, session } = useAuth(); const [appearance, setAppearance] = useState<AppearancePreferences>(DEFAULT_APPEARANCE); const [appearanceSaving, setAppearanceSaving] = useState(false); const [appearanceError, setAppearanceError] = useState<string | null>(null); const appearanceTimeoutRef = useRef<Timeout | null>(null); const appearanceRef = useRef<AppearancePreferences>(DEFAULT_APPEARANCE); const [branding, setBranding] = useState<Branding>(DEFAULT_BRANDING); const [loading, setLoading] = useState(true); const [saving, setSaving] = useState(false); const [error, setError] = useState<string | null>(null); const saveTimeoutRef = useRef<Timeout | null>(null); const businessIdRef = useRef<string | null>(null)
  useEffect(() => { let mounted = true; const loadBranding = async () => { if (!staff?.business_id) { if (mounted) setLoading(false); return }; businessIdRef.current = staff.business_id; setLoading(true); try { const { data, error } = await supabase.from('business_branding').select('*').eq('business_id', staff.business_id).maybeSingle(); if (error && !['PGRST116','404','406'].includes(error.code || '')) console.warn('Branding not available:', error.message); if (!mounted) return; if (data) { let socialLinks = data.social_links; if (typeof socialLinks === 'string') { try { socialLinks = JSON.parse(socialLinks) } catch { socialLinks = {} } }; setBranding({ ...DEFAULT_BRANDING, ...data, font_family: 'Hanken Grotesk Variable', social_links: socialLinks || {} }) } else setBranding(DEFAULT_BRANDING) } catch (err) { if (mounted) setError('Failed to load branding'); console.error('Error loading branding:', err) } finally { if (mounted) setLoading(false) } }; void loadBranding(); return () => { mounted = false } }, [staff?.business_id])
  useEffect(() => { let mounted = true; const loadAppearance = async () => { if (appearanceTimeoutRef.current) { clearTimeout(appearanceTimeoutRef.current); appearanceTimeoutRef.current = null }; const userId = session?.user?.id; if (!userId) { if (mounted) { appearanceRef.current = DEFAULT_APPEARANCE; setAppearance(DEFAULT_APPEARANCE) }; return }; appearanceRef.current = DEFAULT_APPEARANCE; setAppearance(DEFAULT_APPEARANCE); try { const { data, error } = await supabase.from('user_locale').select('appearance_theme_mode,appearance_accent_color,appearance_border_radius,reduced_motion,appearance_density').eq('user_id', userId).maybeSingle(); if (error) throw error; if (mounted) { const next: AppearancePreferences = { ...DEFAULT_APPEARANCE, theme_mode: data?.appearance_theme_mode || 'system', accent_color: data?.appearance_accent_color || '#C9FA00', border_radius: data?.appearance_border_radius || 'lg', reduced_motion: data?.reduced_motion === true, density: data?.appearance_density === 'compact' ? 'compact' : 'comfortable' }; appearanceRef.current = next; setAppearance(next) } } catch (err) { console.warn('Personal appearance preferences unavailable; using defaults:', err) } }; void loadAppearance(); return () => { mounted = false; if (appearanceTimeoutRef.current) { clearTimeout(appearanceTimeoutRef.current); appearanceTimeoutRef.current = null } } }, [session?.user?.id])
  useEffect(() => { if (loading || typeof window === 'undefined') return; setThemeVariables(branding, appearance); const media = window.matchMedia('(prefers-color-scheme: dark)'); const onChange = () => { if (appearance.theme_mode === 'system') setThemeVariables(branding, appearance) }; media.addEventListener?.('change', onChange); if (branding.favicon_url) { let favicon = document.querySelector<HTMLLinkElement>("link[rel='icon']"); if (!favicon) { favicon = document.createElement('link'); favicon.rel = 'icon'; document.head.appendChild(favicon) }; favicon.href = branding.favicon_url }; return () => media.removeEventListener?.('change', onChange) }, [branding, appearance, loading])
  const saveAppearance = useCallback(async (next: AppearancePreferences) => { const userId = session?.user?.id; if (!userId) return; setAppearanceSaving(true); setAppearanceError(null); try { const { error } = await supabase.from('user_locale').upsert({ user_id: userId, appearance_theme_mode: next.theme_mode, appearance_accent_color: next.accent_color, appearance_border_radius: next.border_radius, reduced_motion: next.reduced_motion, appearance_density: next.density, updated_at: new Date().toISOString() }, { onConflict: 'user_id' }); if (error) throw error } catch (err) { console.error('Failed to save personal appearance:', err); setAppearanceError('Could not save appearance preferences. Your current selection remains active on this device.') } finally { setAppearanceSaving(false) } }, [session?.user?.id])
  const updateAppearance = useCallback(async (updates: Partial<AppearancePreferences>) => { const next = { ...appearanceRef.current, ...updates }; appearanceRef.current = next; setAppearance(next); if (appearanceTimeoutRef.current) clearTimeout(appearanceTimeoutRef.current); appearanceTimeoutRef.current = setTimeout(() => { void saveAppearance(next) }, 350) }, [saveAppearance])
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
  return <BrandingContext.Provider value={{ branding, loading, saving, error, updateBranding, uploadLogo, resetBranding, saveBranding, appearance, appearanceSaving, appearanceError, updateAppearance }}>{children}</BrandingContext.Provider>
}
export function useBranding() { const context = useContext(BrandingContext); if (!context) throw new Error('useBranding must be used within BrandingProvider'); return context }
export function useAppearance() { const context = useContext(BrandingContext); if (!context) throw new Error('useAppearance must be used within BrandingProvider'); return { appearance: context.appearance, appearanceSaving: context.appearanceSaving, appearanceError: context.appearanceError, updateAppearance: context.updateAppearance } }
