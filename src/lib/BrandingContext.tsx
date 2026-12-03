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
  primary_color: '#08070C', accent_color: '#C9FA00',
  background_color: '#F5F5F0', surface_color: '#FFFFFF', text_color: '#08070C',
  dark_primary_color: '#C9FA00', dark_accent_color: '#C9FA00', dark_background_color: '#0D0B12', dark_surface_color: '#1B1920', dark_text_color: '#F5F5F0',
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

  // Workspace colours remain available for explicitly branded surfaces and
  // customer-facing assets. They must not overwrite Avenize's product identity.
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

  // Canonical Avenize tokens are invariant across workspace branding.
  const palette = dark ? {
    primary: '#C9FA00',
    primaryHover: '#D7FF4A',
    primarySoft: 'rgba(201, 250, 0, 0.14)',
    accent: '#C9FA00',
    accentFill: '#C9FA00',
    accentSoft: 'rgba(201, 250, 0, 0.14)',
    actionText: '#08070C',
    background: '#0D0B12',
    surface: '#08070C',
    surface2: '#1B1920',
    surface3: '#292630',
    text: '#F5F5F0',
    textSecondary: '#D2D9D2',
    textMuted: '#A7B1AA',
    border: '#354044',
  } : {
    primary: '#111111',
    primaryHover: '#000000',
    primarySoft: 'rgba(17, 17, 17, 0.08)',
    accent: '#687F00',
    accentFill: '#C9FA00',
    accentSoft: 'rgba(201, 250, 0, 0.14)',
    actionText: '#FFFFFF',
    background: '#F5F5F0',
    surface: '#FFFFFF',
    surface2: '#F5F5F5',
    surface3: '#E7E7E7',
    text: '#08070C',
    textSecondary: '#3F3F46',
    textMuted: '#71717A',
    border: '#E7E7E7',
  }

  root.style.setProperty('--av-primary', palette.primary)
  root.style.setProperty('--av-primary-hover', palette.primaryHover)
  root.style.setProperty('--av-primary-active', palette.primaryHover)
  root.style.setProperty('--av-primary-soft', palette.primarySoft)
  root.style.setProperty('--av-primary-subtle', palette.primarySoft)
  root.style.setProperty('--av-accent', palette.accent)
  root.style.setProperty('--av-accent-fill', palette.accentFill)
  root.style.setProperty('--av-accent-soft', palette.accentSoft)
  root.style.setProperty('--av-accent-ink', '#08070C')
  root.style.setProperty('--av-on-primary', palette.actionText)
  root.style.setProperty('--av-primary-contrast', palette.actionText)
  root.style.setProperty('--av-bg', palette.background)
  root.style.setProperty('--av-background', palette.background)
  root.style.setProperty('--av-home-bg', palette.background)
  root.style.setProperty('--av-surface', palette.surface)
  root.style.setProperty('--av-surface-2', palette.surface2)
  root.style.setProperty('--av-surface-3', palette.surface3)
  root.style.setProperty('--av-surface-elevated', palette.surface2 === '#F5F5F5' ? '#FFFFFF' : '#1B1920')
  root.style.setProperty('--av-text', palette.text)
  root.style.setProperty('--av-text-primary', palette.text)
  root.style.setProperty('--av-text-secondary', palette.textSecondary)
  root.style.setProperty('--av-text-muted', palette.textMuted)
  root.style.setProperty('--av-border', palette.border)
  root.style.setProperty('--avenize-primary', palette.primary)
  root.style.setProperty('--avenize-accent', palette.accent)
  root.style.setProperty('--avenize-bg', palette.background)
  root.style.setProperty('--avenize-background', palette.background)
  root.style.setProperty('--avenize-offwhite', palette.background)
  root.style.setProperty('--avenize-accent-start', palette.primary)
  root.style.setProperty('--avenize-accent-end', palette.accent)
  root.style.setProperty('--avenize-text', palette.text)
  root.style.setProperty('--av-font-family', 'var(--av-font-sans)')

  if (branding.border_radius) {
    root.style.setProperty('--av-radius-md', {
      none: '0px', sm: '0.375rem', md: '0.5rem', lg: '0.75rem', xl: '1rem', '2xl': '1.25rem',
    }[branding.border_radius])
  }
  root.dataset.brandTheme = branding.theme_mode
  root.classList.toggle('dark', dark)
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
