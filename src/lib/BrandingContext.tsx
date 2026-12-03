import { createContext, useContext, useState, useEffect, useCallback, ReactNode, useRef } from 'react'
import { supabase } from './supabase'
import { useAuth } from './AuthContext'
import { accessibleAccent, DEFAULT_PERSONAL_ACCENT } from './appearanceColor'

export type AppearancePreferences = {
  theme_mode: 'light' | 'dark' | 'system'
  accent_color: string
  border_radius: 'none' | 'sm' | 'md' | 'lg' | 'xl' | '2xl'
  reduced_motion: boolean
  density: 'comfortable' | 'compact'
}

export const DEFAULT_APPEARANCE: AppearancePreferences = {
  theme_mode: 'system', accent_color: DEFAULT_PERSONAL_ACCENT, border_radius: 'lg', reduced_motion: false, density: 'comfortable',
}
const PERSONAL_RADIUS_SCALE: Record<AppearancePreferences['border_radius'], Record<'sm' | 'md' | 'lg' | 'xl' | '2xl', string>> = {
  none: { sm: '0px', md: '0px', lg: '0px', xl: '0px', '2xl': '0px' },
  sm: { sm: '4px', md: '6px', lg: '8px', xl: '10px', '2xl': '12px' },
  md: { sm: '6px', md: '8px', lg: '10px', xl: '12px', '2xl': '16px' },
  lg: { sm: '8px', md: '12px', lg: '16px', xl: '24px', '2xl': '32px' },
  xl: { sm: '10px', md: '16px', lg: '20px', xl: '28px', '2xl': '36px' },
  '2xl': { sm: '12px', md: '20px', lg: '28px', xl: '36px', '2xl': '48px' },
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


function setThemeVariables(branding: Branding, appearance: AppearancePreferences) {
  const root = document.documentElement
  const dark = appearance.theme_mode === 'dark' ||
    (appearance.theme_mode === 'system' && window.matchMedia('(prefers-color-scheme: dark)').matches)

  root.classList.toggle('dark', dark)
  const palette = getComputedStyle(root)
  const token = (name: string) => palette.getPropertyValue(name).trim()
  const accent = accessibleAccent(appearance.accent_color, token('--av-theme-surface'), DEFAULT_PERSONAL_ACCENT)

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

  // Canonical product palette is owned by the CSS token foundation.
  root.style.setProperty('--av-primary', token('--av-theme-primary'))
  root.style.setProperty('--av-primary-hover', token('--av-theme-primary-hover'))
  root.style.setProperty('--av-primary-active', token('--av-theme-primary-active'))
  root.style.setProperty('--av-primary-soft', token('--av-theme-primary-soft'))
  root.style.setProperty('--av-primary-soft-hover', token('--av-theme-primary-soft-hover'))
  root.style.setProperty('--av-primary-subtle', token('--av-theme-primary-subtle'))
  root.style.setProperty('--av-action-text', token('--av-theme-action-text'))
  root.style.setProperty('--av-accent', accent)
  root.style.setProperty('--av-user-accent', appearance.accent_color)
  root.style.setProperty('--av-accent-soft', `${appearance.accent_color}2E`)
  root.style.setProperty('--av-surface', token('--av-theme-surface'))
  root.style.setProperty('--av-surface-2', token('--av-theme-surface-2'))
  root.style.setProperty('--av-surface-3', token('--av-theme-surface-3'))
  root.style.setProperty('--av-surface-muted', token('--av-theme-surface-2'))
  root.style.setProperty('--av-surface-elevated', token('--av-theme-surface-elevated'))
  root.style.setProperty('--av-home-bg', token('--av-theme-background'))
  root.style.setProperty('--av-bg', token('--av-theme-background'))
  root.style.setProperty('--av-background', token('--av-theme-background'))
  root.style.setProperty('--av-text', token('--av-theme-text'))
  root.style.setProperty('--av-text-primary', token('--av-theme-text'))
  root.style.setProperty('--av-text-secondary', token('--av-theme-text-secondary'))
  root.style.setProperty('--av-text-muted', token('--av-theme-text-muted'))
  root.style.setProperty('--av-text-disabled', token('--av-theme-text-disabled'))
  root.style.setProperty('--av-border', token('--av-theme-border'))
  root.style.setProperty('--av-border-strong', token('--av-theme-border-strong'))
  root.style.setProperty('--av-gradient', 'none')
  root.style.setProperty('--av-atmosphere', 'none')
  root.style.setProperty('--av-font-sans', '"Hanken Grotesk Variable", ui-sans-serif, system-ui, sans-serif')
  root.style.setProperty('--av-font-numeric', '"Hanken Grotesk Variable", ui-sans-serif, system-ui, sans-serif')
  root.style.setProperty('--av-font-family', '"Hanken Grotesk Variable", ui-sans-serif, system-ui, sans-serif')

  const radii = PERSONAL_RADIUS_SCALE[appearance.border_radius]
  for (const [size, value] of Object.entries(radii)) {
    root.style.setProperty(`--av-radius-${size}`, value)
    root.style.setProperty(`--radius-${size}`, value)
  }
  root.style.setProperty('--radius-3xl', radii['2xl'])
  root.style.setProperty('--radius-4xl', radii['2xl'])
  root.dataset.avRadius = appearance.border_radius

  root.dataset.brandTheme = appearance.theme_mode
  root.dataset.theme = appearance.theme_mode
  if (appearance.reduced_motion) root.dataset.reducedMotion = 'true'
  else delete root.dataset.reducedMotion
  root.dataset.avDensity = appearance.density
}

export function BrandingProvider({ children }: { children: ReactNode }) {
  const { staff, session } = useAuth()
  const [appearance, setAppearance] = useState<AppearancePreferences>(DEFAULT_APPEARANCE)
  const [appearanceSaving, setAppearanceSaving] = useState(false)
  const [appearanceError, setAppearanceError] = useState<string | null>(null)
  const appearanceTimeoutRef = useRef<Timeout | null>(null)
  const appearanceRef = useRef<AppearancePreferences>(DEFAULT_APPEARANCE)
  const [branding, setBranding] = useState<Branding>(DEFAULT_BRANDING)
  const brandingRef = useRef<Branding>(DEFAULT_BRANDING)
  const [loading, setLoading] = useState(true)
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const saveTimeoutRef = useRef<Timeout | null>(null)
  const brandingWriteQueueRef = useRef<Promise<void>>(Promise.resolve())
  const businessIdRef = useRef<string | null>(null)
  useEffect(() => {
    let mounted = true
    const loadBranding = async () => {
      if (!staff?.business_id) {
        businessIdRef.current = null
        setSaving(false)
        setError(null)
        brandingRef.current = DEFAULT_BRANDING
        if (mounted) {
          setBranding(DEFAULT_BRANDING)
          setLoading(false)
        }
        return
      }

      businessIdRef.current = staff.business_id
      setLoading(true)
      setSaving(false)
      setError(null)
      try {
        const { data, error } = await supabase
          .from('business_branding')
          .select('*')
          .eq('business_id', staff.business_id)
          .maybeSingle()
        if (error && !['PGRST116', '404', '406'].includes(error.code || '')) {
          console.warn('Branding not available:', error.message)
        }
        if (!mounted) return

        let next = DEFAULT_BRANDING
        if (data) {
          let socialLinks = data.social_links
          if (typeof socialLinks === 'string') {
            try { socialLinks = JSON.parse(socialLinks) } catch { socialLinks = {} }
          }
          next = {
            ...DEFAULT_BRANDING,
            ...data,
            font_family: 'Hanken Grotesk Variable',
            social_links: socialLinks || {},
          }
        }
        brandingRef.current = next
        setBranding(next)
      } catch (err) {
        if (mounted) setError('Failed to load branding')
        console.error('Error loading branding:', err)
      } finally {
        if (mounted) setLoading(false)
      }
    }

    void loadBranding()
    return () => { mounted = false }
  }, [staff?.business_id])
  useEffect(() => { let mounted = true; const loadAppearance = async () => { if (appearanceTimeoutRef.current) { clearTimeout(appearanceTimeoutRef.current); appearanceTimeoutRef.current = null }; const userId = session?.user?.id; if (!userId) { if (mounted) { appearanceRef.current = DEFAULT_APPEARANCE; setAppearance(DEFAULT_APPEARANCE) }; return }; appearanceRef.current = DEFAULT_APPEARANCE; setAppearance(DEFAULT_APPEARANCE); try { const { data, error } = await supabase.from('user_locale').select('appearance_theme_mode,appearance_accent_color,appearance_border_radius,reduced_motion,appearance_density').eq('user_id', userId).maybeSingle(); if (error) throw error; if (mounted) { const next: AppearancePreferences = { ...DEFAULT_APPEARANCE, theme_mode: data?.appearance_theme_mode || 'system', accent_color: data?.appearance_accent_color || DEFAULT_PERSONAL_ACCENT, border_radius: data?.appearance_border_radius || 'lg', reduced_motion: data?.reduced_motion === true, density: data?.appearance_density === 'compact' ? 'compact' : 'comfortable' }; appearanceRef.current = next; setAppearance(next) } } catch (err) { console.warn('Personal appearance preferences unavailable; using defaults:', err) } }; void loadAppearance(); return () => { mounted = false; if (appearanceTimeoutRef.current) { clearTimeout(appearanceTimeoutRef.current); appearanceTimeoutRef.current = null } } }, [session?.user?.id])
  useEffect(() => { if (loading || typeof window === 'undefined') return; setThemeVariables(branding, appearance); const media = window.matchMedia('(prefers-color-scheme: dark)'); const onChange = () => { if (appearance.theme_mode === 'system') setThemeVariables(branding, appearance) }; media.addEventListener?.('change', onChange); if (branding.favicon_url) { let favicon = document.querySelector<HTMLLinkElement>("link[rel='icon']"); if (!favicon) { favicon = document.createElement('link'); favicon.rel = 'icon'; document.head.appendChild(favicon) }; favicon.href = branding.favicon_url }; return () => media.removeEventListener?.('change', onChange) }, [branding, appearance, loading])
  const saveAppearance = useCallback(async (next: AppearancePreferences) => { const userId = session?.user?.id; if (!userId) return; setAppearanceSaving(true); setAppearanceError(null); try { const { error } = await supabase.from('user_locale').upsert({ user_id: userId, appearance_theme_mode: next.theme_mode, appearance_accent_color: next.accent_color, appearance_border_radius: next.border_radius, reduced_motion: next.reduced_motion, appearance_density: next.density, updated_at: new Date().toISOString() }, { onConflict: 'user_id' }); if (error) throw error } catch (err) { console.error('Failed to save personal appearance:', err); setAppearanceError('Could not save appearance preferences. Your current selection remains active on this device.') } finally { setAppearanceSaving(false) } }, [session?.user?.id])
  const updateAppearance = useCallback(async (updates: Partial<AppearancePreferences>) => { const next = { ...appearanceRef.current, ...updates }; appearanceRef.current = next; setAppearance(next); if (appearanceTimeoutRef.current) clearTimeout(appearanceTimeoutRef.current); appearanceTimeoutRef.current = setTimeout(() => { void saveAppearance(next) }, 350) }, [saveAppearance])
  const persistBranding = useCallback(async (snapshot: Branding, businessId: string) => {
    const write = brandingWriteQueueRef.current.catch(() => undefined).then(async () => {
      const isCurrentBusiness = () => businessIdRef.current === businessId
      if (isCurrentBusiness()) {
        setSaving(true)
        setError(null)
      }
      try {
        const { error } = await supabase.from('business_branding').upsert({
          business_id: businessId,
          ...snapshot,
          updated_at: new Date().toISOString(),
        })
        if (error) throw error
      } catch (err) {
        console.error('Error saving branding:', err)
        if (isCurrentBusiness()) setError('Failed to save branding')
      } finally {
        if (isCurrentBusiness()) setSaving(false)
      }
    })
    brandingWriteQueueRef.current = write
    await write
  }, [])

  const saveBranding = useCallback(async () => {
    const businessId = businessIdRef.current
    if (!businessId) return
    await persistBranding(brandingRef.current, businessId)
  }, [persistBranding])

  const updateBranding = useCallback(async (updates: Partial<Branding>) => {
    const next = { ...brandingRef.current, ...updates }
    brandingRef.current = next
    setBranding(next)
    const businessId = businessIdRef.current
    if (saveTimeoutRef.current) clearTimeout(saveTimeoutRef.current)
    saveTimeoutRef.current = setTimeout(() => {
      saveTimeoutRef.current = null
      if (businessId) void persistBranding(next, businessId)
    }, 500)
  }, [persistBranding])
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
      if (businessIdRef.current !== businessId) return null
      const { data: urlData } = supabase.storage.from('brand-assets').getPublicUrl(fileName); const fieldMap = { logo: 'logo_url', logo_dark: 'logo_dark_url', favicon: 'favicon_url' } as const; await updateBranding({ [fieldMap[type]]: urlData.publicUrl }); return urlData.publicUrl
    } catch (err) { console.error('Error uploading logo:', err); return null }
  }, [updateBranding])
  const resetBranding = useCallback(async () => {
    const businessId = businessIdRef.current
    const previous = brandingRef.current
    if (saveTimeoutRef.current) {
      clearTimeout(saveTimeoutRef.current)
      saveTimeoutRef.current = null
    }
    setError(null)
    brandingRef.current = DEFAULT_BRANDING
    setBranding(DEFAULT_BRANDING)
    if (!businessId) return

    const reset = brandingWriteQueueRef.current.catch(() => undefined).then(async () => {
      const isCurrentBusiness = () => businessIdRef.current === businessId
      if (isCurrentBusiness()) setSaving(true)
      try {
        const { error: resetError } = await supabase.from('business_branding').delete().eq('business_id', businessId)
        if (resetError) throw resetError
      } finally {
        if (isCurrentBusiness()) setSaving(false)
      }
    })
    brandingWriteQueueRef.current = reset

    try {
      await reset
    } catch (resetError) {
      console.error('Error resetting branding:', resetError)
      if (businessIdRef.current === businessId && brandingRef.current === DEFAULT_BRANDING) {
        brandingRef.current = previous
        setBranding(previous)
        setError('Failed to reset branding')
      }
      throw resetError
    }
  }, [])
  return <BrandingContext.Provider value={{ branding, loading, saving, error, updateBranding, uploadLogo, resetBranding, saveBranding, appearance, appearanceSaving, appearanceError, updateAppearance }}>{children}</BrandingContext.Provider>
}
export function useBranding() { const context = useContext(BrandingContext); if (!context) throw new Error('useBranding must be used within BrandingProvider'); return context }
export function useAppearance() { const context = useContext(BrandingContext); if (!context) throw new Error('useAppearance must be used within BrandingProvider'); return { appearance: context.appearance, appearanceSaving: context.appearanceSaving, appearanceError: context.appearanceError, updateAppearance: context.updateAppearance } }
