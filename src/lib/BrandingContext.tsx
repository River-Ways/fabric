import { createContext, useContext, useState, useEffect, useCallback, ReactNode, useRef } from 'react'
import { supabase } from './supabase'
import { useAuth } from './AuthContext'
import { DEFAULT_USER_APPEARANCE, isDefaultUserAppearance, normalizeUserAppearance, UserAppearance } from './appearancePreferences'
const APPEARANCE_STORAGE_KEY = (userId: string) => `avenize.appearance.${userId}`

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

type BrandingContextType = {
  branding: Branding
  loading: boolean
  saving: boolean
  error: string | null
  appearance: UserAppearance
  appearanceReady: boolean
  appearanceSaving: boolean
  appearanceError: string | null
  updateAppearance: (updates: Partial<UserAppearance>) => void
  updateBranding: (updates: Partial<Branding>) => Promise<void>
  uploadLogo: (file: File, type: 'logo' | 'logo_dark' | 'favicon') => Promise<string | null>
  resetBranding: () => Promise<void>
  saveBranding: () => Promise<void>
}
type Timeout = ReturnType<typeof setTimeout>
const BrandingContext = createContext<BrandingContextType | undefined>(undefined)

function safeColor(value: string | null | undefined, fallback: string): string {
  const candidate = typeof value === 'string' ? value.trim() : ''
  if (!candidate || candidate.length > 64) return fallback
  try {
    return typeof CSS !== 'undefined' && CSS.supports('color', candidate) ? candidate : fallback
  } catch {
    return fallback
  }
}

function colorToRgb(value: string): [number, number, number] | null {
  const hex = value.match(/^#([0-9a-f]{3}|[0-9a-f]{6})$/i)?.[1]
  if (hex) {
    const normalized = hex.length === 3 ? hex.split('').map((part) => part + part).join('') : hex
    return [0, 2, 4].map((index) => parseInt(normalized.slice(index, index + 2), 16)) as [number, number, number]
  }

  // CSS.supports accepts HSL, named colours and color-mix(), but those formats
  // cannot be measured by the hex/RGB parser alone. Ask the browser to resolve
  // valid CSS colour syntax to its computed RGB representation before contrast
  // calculation; retain the original value for non-browser/test environments.
  let normalizedValue = value
  if (typeof document !== 'undefined' && typeof window !== 'undefined') {
    const probe = document.createElement('span')
    probe.style.color = value
    if (probe.style.color) {
      const mountNode = document.body || document.documentElement
      mountNode.appendChild(probe)
      normalizedValue = window.getComputedStyle(probe).color || value
      probe.remove()
    }
  }

  const rgb = normalizedValue.match(/^rgba?\(\s*(\d+(?:\.\d+)?)\s*,\s*(\d+(?:\.\d+)?)\s*,\s*(\d+(?:\.\d+)?)/i)
  return rgb ? [Number(rgb[1]), Number(rgb[2]), Number(rgb[3])] : null
}

function readableTextColor(background: string): string {
  const rgb = colorToRgb(background)
  if (!rgb) return 'var(--av-product-obsidian)'
  const channels = rgb.map((channel) => {
    const value = channel / 255
    return value <= 0.04045 ? value / 12.92 : ((value + 0.055) / 1.055) ** 2.4
  })
  const luminance = 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
  return luminance > 0.179 ? 'var(--av-product-obsidian)' : 'var(--av-editorial-surface)'
}

function relativeLuminance(value: string): number | null {
  const rgb = colorToRgb(value)
  if (!rgb) return null
  const channels = rgb.map((channel) => {
    const normalized = channel / 255
    return normalized <= 0.04045 ? normalized / 12.92 : ((normalized + 0.055) / 1.055) ** 2.4
  })
  return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
}

function contrastRatio(foreground: string, background: string): number {
  const foregroundLuminance = relativeLuminance(foreground)
  const backgroundLuminance = relativeLuminance(background)
  if (foregroundLuminance === null || backgroundLuminance === null) return 0
  const lighter = Math.max(foregroundLuminance, backgroundLuminance)
  const darker = Math.min(foregroundLuminance, backgroundLuminance)
  return (lighter + 0.05) / (darker + 0.05)
}

function accessibleAccent(candidate: string, surface: string, fallback: string): string {
  return contrastRatio(candidate, surface) >= 4.5 ? candidate : fallback
}

function setThemeVariables(branding: Branding, appearance: UserAppearance) {
  const root = document.documentElement
  const selectedMode = appearance.theme === 'workspace' ? branding.theme_mode : appearance.theme
  const dark = selectedMode === 'dark' ||
    (selectedMode === 'system' && window.matchMedia('(prefers-color-scheme: dark)').matches)

  // Apply the mode before reading CSS-owned fallbacks and semantic tokens.
  root.classList.toggle('dark', dark)
  const computed = window.getComputedStyle(root)
  const token = (name: string) => {
    const current = window.getComputedStyle(root)
    return current.getPropertyValue(name).trim() || computed.getPropertyValue(name).trim()
  }

  const tenantPrimary = safeColor(dark ? branding.dark_primary_color : branding.primary_color, dark ? 'var(--av-product-lime)' : 'var(--av-product-obsidian)')
  const tenantAccent = safeColor(dark ? branding.dark_accent_color : branding.accent_color, 'var(--av-product-lime)')
  const tenantBackground = safeColor(dark ? branding.dark_background_color : branding.background_color, dark ? 'var(--av-editorial-dark-canvas)' : 'var(--av-editorial-canvas)')
  const tenantSurface = safeColor(dark ? branding.dark_surface_color : branding.surface_color, dark ? 'var(--av-editorial-dark-surface)' : 'var(--av-editorial-surface)')
  const tenantText = safeColor(dark ? branding.dark_text_color : branding.text_color, dark ? 'var(--av-editorial-canvas)' : 'var(--av-product-obsidian)')

  // Workspace tokens are separate from the invariant Avenize product palette.
  root.style.setProperty('--av-tenant-primary', tenantPrimary)
  root.style.setProperty('--av-tenant-accent', tenantAccent)
  root.style.setProperty('--av-tenant-background', tenantBackground)
  root.style.setProperty('--av-tenant-surface', tenantSurface)
  root.style.setProperty('--av-tenant-text', tenantText)
  root.style.setProperty('--av-workspace-primary', tenantPrimary)
  root.style.setProperty('--av-workspace-accent', tenantAccent)
  root.style.setProperty('--av-brand-primary', tenantPrimary)
  root.style.setProperty('--av-brand-accent', tenantAccent)

  // A personal accent overrides semantic theme tokens only for this user.
  // It never changes the workspace palette or Avenize's product mark/tokens.
  const primary = safeColor(appearance.accentColor, tenantPrimary)
  const accentFill = safeColor(appearance.accentColor, tenantAccent)
  const accentFallback = dark ? 'var(--av-product-lime)' : 'var(--av-brand-accent-text)'
  const accent = accessibleAccent(accentFill, tenantSurface, accentFallback)
  const actionText = readableTextColor(primary)
  if (appearance.accentColor) root.style.setProperty('--av-user-accent', primary)
  else root.style.removeProperty('--av-user-accent')

  // The CSS theme layer is the only dynamic palette surface. Product identity
  // stays in --av-brand-obsidian / --av-brand-electric-lime; tenant and user
  // preferences only supply semantic theme-token values.
  root.style.setProperty('--av-theme-primary', primary)
  root.style.setProperty('--av-theme-primary-hover', 'color-mix(in srgb, ' + primary + ' 86%, ' + tenantText + ')')
  root.style.setProperty('--av-theme-primary-active', 'color-mix(in srgb, ' + primary + ' 76%, ' + tenantText + ')')
  root.style.setProperty('--av-theme-primary-soft', 'color-mix(in srgb, ' + primary + ' 12%, transparent)')
  root.style.setProperty('--av-theme-primary-soft-hover', 'color-mix(in srgb, ' + primary + ' 18%, transparent)')
  root.style.setProperty('--av-theme-primary-subtle', 'color-mix(in srgb, ' + primary + ' 7%, transparent)')
  root.style.setProperty('--av-theme-accent', accent)
  root.style.setProperty('--av-theme-accent-fill', accentFill)
  root.style.setProperty('--av-theme-accent-soft', 'color-mix(in srgb, ' + accentFill + ' 18%, transparent)')
  root.style.setProperty('--av-theme-background', tenantBackground)
  root.style.setProperty('--av-theme-surface', tenantSurface)
  root.style.setProperty('--av-theme-surface-2', 'color-mix(in srgb, ' + tenantSurface + ' 88%, ' + tenantText + ')')
  root.style.setProperty('--av-theme-surface-3', 'color-mix(in srgb, ' + tenantSurface + ' 76%, ' + tenantText + ')')
  root.style.setProperty('--av-theme-surface-elevated', tenantSurface)
  root.style.setProperty('--av-theme-text', tenantText)
  root.style.setProperty('--av-theme-text-secondary', 'color-mix(in srgb, ' + tenantText + ' 72%, transparent)')
  root.style.setProperty('--av-theme-text-muted', 'color-mix(in srgb, ' + tenantText + ' 52%, transparent)')
  root.style.setProperty('--av-theme-text-disabled', 'color-mix(in srgb, ' + tenantText + ' 36%, transparent)')
  root.style.setProperty('--av-theme-border', 'color-mix(in srgb, ' + tenantText + ' 16%, transparent)')
  root.style.setProperty('--av-theme-border-strong', 'color-mix(in srgb, ' + tenantText + ' 26%, transparent)')
  root.style.setProperty('--av-theme-action-text', actionText)

  // Legacy component aliases map to CSS-owned semantic theme tokens. The
  // aliases never become a second product or tenant palette.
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
  const radiusPreference = appearance.borderRadius === 'workspace' ? branding.border_radius : appearance.borderRadius
  const radiusScale = {
    none: ['0px', '0px'],
    sm: ['10px', '6px'],
    md: ['14px', '8px'],
    lg: ['18px', '12px'],
    xl: ['24px', '16px'],
    '2xl': ['30px', '20px'],
  } as const
  const resolvedRadius = radiusPreference in radiusScale ? radiusPreference as keyof typeof radiusScale : 'lg'
  const [cardRadius, innerRadius] = radiusScale[resolvedRadius]
  const cssRadius = { none: '0px', sm: '0.375rem', md: '0.5rem', lg: '0.75rem', xl: '1rem', '2xl': '1.25rem' }[resolvedRadius]
  root.style.setProperty('--av-radius-md', cssRadius)
  root.style.setProperty('--av-editorial-card-radius', cardRadius)
  root.style.setProperty('--av-editorial-inner-radius', innerRadius)
  root.dataset.brandTheme = selectedMode
  root.dataset.userAppearanceTheme = appearance.theme
  root.dataset.appearanceDensity = appearance.density
  root.dataset.appearanceRadius = appearance.borderRadius
  root.dataset.reducedMotion = String(appearance.reducedMotion)
  root.dataset.avenizeTheme = dark ? 'dark' : 'light'
}

export function BrandingProvider({ children }: { children: ReactNode }) {
  const { staff } = useAuth()
  const [branding, setBranding] = useState<Branding>(DEFAULT_BRANDING)
  const [loading, setLoading] = useState(true)
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [appearance, setAppearance] = useState<UserAppearance>(DEFAULT_USER_APPEARANCE)
  const [appearanceReady, setAppearanceReady] = useState(false)
  const [appearanceUserId, setAppearanceUserId] = useState<string | null>(null)
  const [appearanceSaving, setAppearanceSaving] = useState(false)
  const [appearanceError, setAppearanceError] = useState<string | null>(null)
  const saveTimeoutRef = useRef<Timeout | null>(null)
  const appearanceTimeoutRef = useRef<Timeout | null>(null)
  const appearanceRef = useRef<UserAppearance>(DEFAULT_USER_APPEARANCE)
  const appearanceUserIdRef = useRef<string | null>(null)
  const businessIdRef = useRef<string | null>(null)
  const brandingRef = useRef<Branding>(DEFAULT_BRANDING)

  const persistAppearance = useCallback(async (snapshot: UserAppearance, userId: string) => {
    if (!userId || appearanceUserIdRef.current !== userId) return
    setAppearanceSaving(true)
    setAppearanceError(null)
    try {
      const { error } = await supabase.from('user_locale').upsert({
        user_id: userId,
        appearance_theme_mode: snapshot.theme,
        appearance_accent_color: snapshot.accentColor,
        appearance_border_radius: snapshot.borderRadius,
        appearance_density: snapshot.density,
        reduced_motion: snapshot.reducedMotion,
        updated_at: new Date().toISOString(),
      }, { onConflict: 'user_id' })
      if (error) throw error
      if (appearanceUserIdRef.current === userId) {
        try { window.localStorage.removeItem(APPEARANCE_STORAGE_KEY(userId)) } catch { /* storage may be unavailable */ }
        setAppearanceError(null)
      }
    } catch (err) {
      console.error('Error saving personal appearance:', err)
      if (appearanceUserIdRef.current === userId) {
        setAppearanceError('Could not sync appearance preferences. Your current choices remain active.')
      }
    } finally {
      if (appearanceUserIdRef.current === userId) setAppearanceSaving(false)
    }
  }, [])

  useEffect(() => {
    let mounted = true
    const userId = staff?.user_id ?? null
    if (appearanceTimeoutRef.current) clearTimeout(appearanceTimeoutRef.current)
    appearanceTimeoutRef.current = null
    appearanceUserIdRef.current = userId
    setAppearanceReady(false)
    setAppearanceSaving(false)
    setAppearanceError(null)

    if (!userId) {
      appearanceRef.current = DEFAULT_USER_APPEARANCE
      setAppearance(DEFAULT_USER_APPEARANCE)
      setAppearanceUserId(null)
      setAppearanceReady(true)
      return () => { mounted = false }
    }

    const loadAppearance = async () => {
      let next = DEFAULT_USER_APPEARANCE
      let migrateLocalPreference = false
      try {
        const { data, error } = await supabase.from('user_locale')
          .select('appearance_theme_mode, appearance_accent_color, appearance_border_radius, appearance_density, reduced_motion')
          .eq('user_id', userId).maybeSingle()
        if (error) throw error
        if (data) {
          next = normalizeUserAppearance(data)
          // The migration backfills existing locale rows with defaults. If a
          // legacy browser preference still exists, prefer it only while the
          // account row is untouched/default, then sync it to the account row.
          if (isDefaultUserAppearance(next)) {
            try {
              const stored = window.localStorage.getItem(APPEARANCE_STORAGE_KEY(userId))
              if (stored) {
                const legacy = normalizeUserAppearance(JSON.parse(stored))
                if (!isDefaultUserAppearance(legacy)) {
                  next = legacy
                  migrateLocalPreference = true
                }
              }
            } catch { /* ignore malformed or unavailable legacy browser storage */ }
          }
        } else {
          const stored = window.localStorage.getItem(APPEARANCE_STORAGE_KEY(userId))
          if (stored) {
            next = normalizeUserAppearance(JSON.parse(stored))
            migrateLocalPreference = !isDefaultUserAppearance(next)
          }
        }
      } catch (err) {
        console.error('Error loading personal appearance:', err)
        try {
          const stored = window.localStorage.getItem(APPEARANCE_STORAGE_KEY(userId))
          if (stored) next = normalizeUserAppearance(JSON.parse(stored))
        } catch { /* keep defaults when legacy browser storage is unavailable */ }
        if (mounted && appearanceUserIdRef.current === userId) {
          setAppearanceError('Appearance sync is unavailable. Your saved choices remain active on this device.')
        }
      }

      if (!mounted || appearanceUserIdRef.current !== userId) return
      appearanceRef.current = next
      setAppearance(next)
      setAppearanceUserId(userId)
      setAppearanceReady(true)
      if (migrateLocalPreference) void persistAppearance(next, userId)
    }

    void loadAppearance()
    return () => {
      mounted = false
      if (appearanceTimeoutRef.current) clearTimeout(appearanceTimeoutRef.current)
      appearanceTimeoutRef.current = null
    }
  }, [staff?.user_id, persistAppearance])

  const updateAppearance = useCallback((updates: Partial<UserAppearance>) => {
    const userId = staff?.user_id ?? null
    const previous = appearanceRef.current
    const next = { ...previous, ...updates }
    if (next.accentColor && !/^#[0-9a-f]{6}$/i.test(next.accentColor)) {
      next.accentColor = previous.accentColor
    }
    appearanceRef.current = next
    setAppearance(next)
    setAppearanceError(null)

    if (appearanceTimeoutRef.current) clearTimeout(appearanceTimeoutRef.current)
    appearanceTimeoutRef.current = null
    if (userId && appearanceUserIdRef.current === userId) {
      setAppearanceSaving(true)
      appearanceTimeoutRef.current = setTimeout(() => {
        appearanceTimeoutRef.current = null
        void persistAppearance(next, userId)
      }, 450)
    }
  }, [staff?.user_id, persistAppearance])

  useEffect(() => {
    let mounted = true
    const businessId = staff?.business_id ?? null
    if (saveTimeoutRef.current) clearTimeout(saveTimeoutRef.current)
    saveTimeoutRef.current = null
    businessIdRef.current = businessId

    // Clear the previous tenant's branding immediately. Waiting for the next
    // tenant's network read would leave the old workspace palette visible while
    // the provider is loading, even though writes are already tenant-guarded.
    brandingRef.current = DEFAULT_BRANDING
    setBranding(DEFAULT_BRANDING)
    setError(null)
    if (typeof window !== 'undefined') {
      setThemeVariables(DEFAULT_BRANDING, DEFAULT_USER_APPEARANCE)
    }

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
    if (loading || !appearanceReady || appearanceUserId !== (staff?.user_id ?? null) || typeof window === 'undefined') return
    setThemeVariables(branding, appearance)
    const media = window.matchMedia('(prefers-color-scheme: dark)')
    const onChange = () => {
      if ((appearance.theme === 'system') || (appearance.theme === 'workspace' && branding.theme_mode === 'system')) setThemeVariables(branding, appearance)
    }
    media.addEventListener?.('change', onChange)
    // Always restore the canonical favicon when a workspace has no custom
    // icon. Without this fallback, a previous tenant's favicon survives a
    // tenant switch or a branding reset in the current browser tab.
    let favicon = document.querySelector<HTMLLinkElement>("link[rel='icon']")
    if (!favicon) {
      favicon = document.createElement('link')
      favicon.rel = 'icon'
      document.head.appendChild(favicon)
    }
    favicon.href = branding.favicon_url || '/favicon.svg'
    return () => media.removeEventListener?.('change', onChange)
  }, [branding, loading, appearance, appearanceReady, appearanceUserId, staff?.user_id])

  const persistBranding = useCallback(async (snapshot: Branding, businessId: string) => {
    // Persist the exact latest snapshot for this tenant, never stale render-time state.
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
    if (businessId) await persistBranding(brandingRef.current, businessId)
  }, [persistBranding])

  const updateBranding = useCallback(async (updates: Partial<Branding>) => {
    const nextBranding = { ...brandingRef.current, ...updates }
    brandingRef.current = nextBranding
    setBranding(nextBranding)
    if (saveTimeoutRef.current) clearTimeout(saveTimeoutRef.current)
    const businessId = businessIdRef.current
    if (!businessId) return
    saveTimeoutRef.current = setTimeout(() => {
      saveTimeoutRef.current = null
      void persistBranding(nextBranding, businessId)
    }, 500)
  }, [persistBranding])

  const uploadLogo = useCallback(async (file: File, type: 'logo' | 'logo_dark' | 'favicon'): Promise<string | null> => {
    if (!businessIdRef.current) return null
    const rules = type === 'favicon'
      ? { maxBytes: 1 * 1024 * 1024, mimes: new Set(['image/png', 'image/x-icon', 'image/vnd.microsoft.icon']) }
      : { maxBytes: 5 * 1024 * 1024, mimes: new Set(['image/png', 'image/jpeg', 'image/webp']) }
    if (file.size <= 0 || file.size > rules.maxBytes || !rules.mimes.has(file.type)) {
      setError(type === 'favicon' ? 'Favicon must be a supported image under 1 MB.' : 'Logo must be PNG, JPEG or WebP under 5 MB.')
      return null
    }
    try {
      const businessId = businessIdRef.current
      const ext = file.type === 'image/jpeg' ? 'jpg' : file.type === 'image/webp' ? 'webp' : file.type.includes('icon') ? 'ico' : 'png'
      const fileName = `${businessId}/${type}/${crypto.randomUUID()}.${ext}`
      const { error } = await supabase.storage.from('brand-assets').upload(fileName, file, {
        cacheControl: '3600', upsert: false, contentType: file.type,
      })
      if (error || businessIdRef.current !== businessId) {
        if (error) console.error('Error uploading logo:', error)
        return null
      }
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
    <BrandingContext.Provider value={{ branding, loading, saving, error, appearance, appearanceReady, appearanceSaving, appearanceError, updateAppearance, updateBranding, uploadLogo, resetBranding, saveBranding }}>
      {children}
    </BrandingContext.Provider>
  )
}
export function useBranding() { const context = useContext(BrandingContext); if (!context) throw new Error('useBranding must be used within BrandingProvider'); return context }
