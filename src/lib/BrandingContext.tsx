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

const BRAND_OBSIDIAN = '#08070C'
const BRAND_ELECTRIC_LIME = '#C9FA00'
const BRAND_LIGHT_CANVAS = '#F5F5F0'
const BRAND_WHITE = '#FFFFFF'
const BRAND_DARK_BACKGROUND = '#0D0B12'
const BRAND_DARK_SURFACE = '#1B1920'

const DEFAULT_BRANDING: Branding = {
  brand_name: null, tagline: null, custom_name: null, custom_tagline: null,
  logo_url: null, logo_dark_url: null, favicon_url: null, og_image_url: null,
  primary_color: BRAND_OBSIDIAN, accent_color: BRAND_ELECTRIC_LIME,
  background_color: BRAND_LIGHT_CANVAS, surface_color: BRAND_WHITE, text_color: BRAND_OBSIDIAN,
  dark_primary_color: BRAND_ELECTRIC_LIME, dark_accent_color: BRAND_ELECTRIC_LIME,
  dark_background_color: BRAND_DARK_BACKGROUND, dark_surface_color: BRAND_DARK_SURFACE, dark_text_color: BRAND_LIGHT_CANVAS,
  theme_mode: 'system', border_radius: 'lg', font_family: 'default', button_style: 'rounded',
  website: null, phone: null, email: null, address: null, social_links: {},
}

type BrandingContextType = { branding: Branding; loading: boolean; saving: boolean; error: string | null; updateBranding: (updates: Partial<Branding>) => Promise<void>; uploadLogo: (file: File, type: 'logo' | 'logo_dark' | 'favicon') => Promise<string | null>; resetBranding: () => Promise<void>; saveBranding: () => Promise<void> }
type Timeout = ReturnType<typeof setTimeout>
const BrandingContext = createContext<BrandingContextType | undefined>(undefined)

function setThemeVariables(branding: Branding) {
  const root = document.documentElement
  const dark = branding.theme_mode === 'dark' ||
    (branding.theme_mode === 'system' && window.matchMedia('(prefers-color-scheme: dark)').matches)

  // Apply the mode before reading the CSS-owned theme tokens.
  root.classList.toggle('dark', dark)
  const computed = window.getComputedStyle(root)
  const token = (name: string) => computed.getPropertyValue(name).trim()

  // Workspace colours remain separate from the invariant Avenize product palette.
  const tenantPrimary = dark ? branding.dark_primary_color : branding.primary_color
  const tenantAccent = dark ? branding.dark_accent_color : branding.accent_color
  const tenantBackground = dark ? branding.dark_background_color : branding.background_color
  const tenantSurface = dark ? branding.dark_surface_color : branding.surface_color
  const tenantText = dark ? branding.dark_text_color : branding.text_color
  root.style.setProperty('--av-tenant-primary', tenantPrimary)
  root.style.setProperty('--av-tenant-accent', tenantAccent)
  root.style.setProperty('--av-tenant-background', tenantBackground)
  root.style.setProperty('--av-tenant-surface', tenantSurface)
  root.style.setProperty('--av-tenant-text', tenantText)
  root.style.setProperty('--av-workspace-primary', tenantPrimary)
  root.style.setProperty('--av-workspace-accent', tenantAccent)

  // CSS is the single source of truth for palette values; this function only
  // maps canonical theme tokens onto legacy component aliases.
  const themeTokenMap: Record<string, string> = {
    '--av-primary': '--av-theme-primary',
    '--av-primary-hover': '--av-theme-primary-hover',
    '--av-primary-active': '--av-theme-primary-active',
    '--av-primary-soft': '--av-theme-primary-soft',
    '--av-primary-soft-hover': '--av-theme-primary-soft-hover',
    '--av-primary-subtle': '--av-theme-primary-subtle',
    '--av-accent': '--av-theme-accent',
    '--av-accent-fill': '--av-theme-accent-fill',
    '--av-accent-soft': '--av-theme-accent-soft',
    '--av-accent-ink': '--av-brand-obsidian',
    '--av-on-primary': '--av-theme-action-text',
    '--av-action-text': '--av-theme-action-text',
    '--av-primary-contrast': '--av-theme-action-text',
    '--av-bg': '--av-theme-background',
    '--av-background': '--av-theme-background',
    '--av-home-bg': '--av-theme-background',
    '--av-surface': '--av-theme-surface',
    '--av-surface-2': '--av-theme-surface-2',
    '--av-surface-3': '--av-theme-surface-3',
    '--av-surface-muted': '--av-theme-surface-2',
    '--av-surface-elevated': '--av-theme-surface-elevated',
    '--av-text': '--av-theme-text',
    '--av-text-primary': '--av-theme-text',
    '--av-text-secondary': '--av-theme-text-secondary',
    '--av-text-muted': '--av-theme-text-muted',
    '--av-text-disabled': '--av-theme-text-disabled',
    '--av-border': '--av-theme-border',
    '--av-border-strong': '--av-theme-border-strong',
    '--avenize-primary': '--av-theme-primary',
    '--avenize-accent': '--av-theme-accent',
    '--avenize-bg': '--av-theme-background',
    '--avenize-background': '--av-theme-background',
    '--avenize-offwhite': '--av-theme-background',
    '--avenize-accent-start': '--av-theme-primary',
    '--avenize-accent-end': '--av-theme-accent',
    '--avenize-text': '--av-theme-text',
  }
  for (const [target, source] of Object.entries(themeTokenMap)) {
    const value = token(source)
    if (value) root.style.setProperty(target, value)
  }

  root.style.setProperty('--av-font-family', 'var(--av-font-sans)')
  if (branding.border_radius) {
    root.style.setProperty('--av-radius-md', {
      none: '0px', sm: '0.375rem', md: '0.5rem', lg: '0.75rem', xl: '1rem', '2xl': '1.25rem',
    }[branding.border_radius])
  }
  root.dataset.brandTheme = branding.theme_mode
}
export function BrandingProvider({ children }: { children: ReactNode }) {
  const { staff } = useAuth()
  const [branding, setBranding] = useState<Branding>(DEFAULT_BRANDING)
  const [loading, setLoading] = useState(true)
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const saveTimeoutRef = useRef<Timeout | null>(null)
  const businessIdRef = useRef<string | null>(null)
  const brandingRef = useRef<Branding>(DEFAULT_BRANDING)

  useEffect(() => {
    let mounted = true
    const businessId = staff?.business_id ?? null

    // Cancel pending writes before changing tenant context.
    if (saveTimeoutRef.current) clearTimeout(saveTimeoutRef.current)
    saveTimeoutRef.current = null
    businessIdRef.current = businessId

    const loadBranding = async () => {
      if (!businessId) {
        brandingRef.current = DEFAULT_BRANDING
        setBranding(DEFAULT_BRANDING)
        setLoading(false)
        return
      }

      setLoading(true)
      try {
        const { data, error } = await supabase.from('business_branding')
          .select('*').eq('business_id', businessId).maybeSingle()
        if (error && !['PGRST116', '404', '406'].includes(error.code || '')) {
          console.warn('Branding not available:', error.message)
        }
        if (!mounted || businessIdRef.current !== businessId) return

        let nextBranding = DEFAULT_BRANDING
        if (data) {
          let socialLinks = data.social_links
          if (typeof socialLinks === 'string') {
            try { socialLinks = JSON.parse(socialLinks) } catch { socialLinks = {} }
          }
          nextBranding = { ...DEFAULT_BRANDING, ...data, social_links: socialLinks || {} }
        }
        brandingRef.current = nextBranding
        setBranding(nextBranding)
      } catch (err) {
        if (mounted && businessIdRef.current === businessId) {
          setError('Failed to load branding')
          console.error('Error loading branding:', err)
        }
      } finally {
        if (mounted && businessIdRef.current === businessId) setLoading(false)
      }
    }

    void loadBranding()
    return () => {
      mounted = false
      if (saveTimeoutRef.current) clearTimeout(saveTimeoutRef.current)
      saveTimeoutRef.current = null
    }
  }, [staff?.business_id])

  useEffect(() => {
    if (loading || typeof window === 'undefined') return
    setThemeVariables(branding)
    const media = window.matchMedia('(prefers-color-scheme: dark)')
    const onChange = () => {
      if (branding.theme_mode === 'system') setThemeVariables(branding)
    }
    media.addEventListener?.('change', onChange)
    if (branding.favicon_url) {
      let favicon = document.querySelector<HTMLLinkElement>("link[rel='icon']")
      if (!favicon) {
        favicon = document.createElement('link')
        favicon.rel = 'icon'
        document.head.appendChild(favicon)
      }
      favicon.href = branding.favicon_url
    }
    return () => media.removeEventListener?.('change', onChange)
  }, [branding, loading])

  const persistBranding = useCallback(async (snapshot: Branding, businessId: string) => {
    if (!businessId || businessIdRef.current !== businessId) return
    setSaving(true)
    setError(null)
    try {
      const { error } = await supabase.from('business_branding').upsert({
        business_id: businessId,
        ...snapshot,
        updated_at: new Date().toISOString(),
      })
      if (error) {
        console.error('Error saving branding:', error)
        if (businessIdRef.current === businessId) setError('Failed to save branding')
      }
    } catch (err) {
      console.error('Error saving branding:', err)
      if (businessIdRef.current === businessId) setError('Failed to save branding')
    } finally {
      if (businessIdRef.current === businessId) setSaving(false)
    }
  }, [])

  const saveBranding = useCallback(async () => {
    const businessId = businessIdRef.current
    if (!businessId) return
    await persistBranding(brandingRef.current, businessId)
  }, [persistBranding])

  const updateBranding = useCallback(async (updates: Partial<Branding>) => {
    const nextBranding = { ...brandingRef.current, ...updates }
    brandingRef.current = nextBranding
    setBranding(nextBranding)

    if (saveTimeoutRef.current) clearTimeout(saveTimeoutRef.current)
    const businessId = businessIdRef.current
    if (!businessId) return

    // Persist the exact latest snapshot, not a stale render-time closure.
    saveTimeoutRef.current = setTimeout(() => {
      saveTimeoutRef.current = null
      void persistBranding(nextBranding, businessId)
    }, 500)
  }, [persistBranding])

  const uploadLogo = useCallback(async (file: File, type: 'logo' | 'logo_dark' | 'favicon'): Promise<string | null> => {
    const businessId = businessIdRef.current
    if (!businessId) return null
    const rules = type === 'favicon'
      ? { maxBytes: 1 * 1024 * 1024, mimes: new Set(['image/png', 'image/x-icon', 'image/vnd.microsoft.icon']) }
      : { maxBytes: 5 * 1024 * 1024, mimes: new Set(['image/png', 'image/jpeg', 'image/webp']) }
    if (file.size <= 0 || file.size > rules.maxBytes || !rules.mimes.has(file.type)) {
      setError(type === 'favicon' ? 'Favicon must be a supported image under 1 MB.' : 'Logo must be PNG, JPEG or WebP under 5 MB.')
      return null
    }
    try {
      const ext = file.type === 'image/jpeg' ? 'jpg' : file.type === 'image/webp' ? 'webp' : file.type.includes('icon') ? 'ico' : 'png'
      const fileName = `${businessId}/${type}/${crypto.randomUUID()}.${ext}`
      const { error } = await supabase.storage.from('brand-assets').upload(fileName, file, {
        cacheControl: '3600', upsert: false, contentType: file.type,
      })
      if (error) {
        console.error('Error uploading logo:', error)
        return null
      }
      if (businessIdRef.current !== businessId) return null
      const { data: urlData } = supabase.storage.from('brand-assets').getPublicUrl(fileName)
      const fieldMap = { logo: 'logo_url', logo_dark: 'logo_dark_url', favicon: 'favicon_url' } as const
      await updateBranding({ [fieldMap[type]]: urlData.publicUrl })
      return urlData.publicUrl
    } catch (err) {
      console.error('Error uploading logo:', err)
      return null
    }
  }, [updateBranding])

  const resetBranding = useCallback(async () => {
    const businessId = businessIdRef.current
    if (saveTimeoutRef.current) clearTimeout(saveTimeoutRef.current)
    saveTimeoutRef.current = null
    brandingRef.current = DEFAULT_BRANDING
    setBranding(DEFAULT_BRANDING)
    if (!businessId) return

    const { error: resetError } = await supabase.from('business_branding')
      .delete().eq('business_id', businessId)
    if (resetError) {
      console.error('Error resetting branding:', resetError)
      if (businessIdRef.current === businessId) setError('Failed to reset branding')
      throw resetError
    }
  }, [])

  return (
    <BrandingContext.Provider value={{ branding, loading, saving, error, updateBranding, uploadLogo, resetBranding, saveBranding }}>
      {children}
    </BrandingContext.Provider>
  )
}
export function useBranding() { const context = useContext(BrandingContext); if (!context) throw new Error('useBranding must be used within BrandingProvider'); return context }
