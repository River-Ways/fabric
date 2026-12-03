import { createContext, useContext, useState, useEffect, useCallback, ReactNode, useRef } from 'react'
import { supabase } from './supabase'
import { useAuth } from './AuthContext'
import { useActiveBusinessId } from './BusinessContext'

export type Branding = {
  brand_name: string | null
  tagline: string | null
  brand_voice: string | null
  brand_guidelines: string | null
  messaging_pillars: string[]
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
  brand_name: null, tagline: null, brand_voice: null, brand_guidelines: null, messaging_pillars: [], custom_name: null, custom_tagline: null,
  logo_url: null, logo_dark_url: null, favicon_url: null, og_image_url: null,
  primary_color: '#08070C', accent_color: '#C9FA00',
  background_color: '#F5F5F0', surface_color: '#FFFFFF', text_color: '#08070C',
  dark_primary_color: '#C9FA00', dark_accent_color: '#C9FA00',
  dark_background_color: '#0D0B12', dark_surface_color: '#1B1920', dark_text_color: '#F5F5F0',
  theme_mode: 'system', border_radius: 'lg', font_family: 'Hanken Grotesk Variable', button_style: 'rounded',
  website: null, phone: null, email: null, address: null, social_links: {},
}

type BrandingContextType = { branding: Branding; loading: boolean; saving: boolean; error: string | null; updateBranding: (updates: Partial<Branding>) => Promise<void>; uploadLogo: (file: File, type: 'logo' | 'logo_dark' | 'favicon') => Promise<string | null>; resetBranding: () => Promise<void>; saveBranding: () => Promise<boolean> }
type Timeout = ReturnType<typeof setTimeout>
const BrandingContext = createContext<BrandingContextType | undefined>(undefined)

function setThemeVariables(branding: Branding) {
  const root = document.documentElement
  const dark = branding.theme_mode === 'dark' ||
    (branding.theme_mode === 'system' && window.matchMedia('(prefers-color-scheme: dark)').matches)

  // Tenant colours remain available for explicitly branded exports and
  // customer-facing assets; they must never replace Avenize's product identity.
  root.style.setProperty('--av-tenant-primary', branding.primary_color)
  root.style.setProperty('--av-tenant-accent', branding.accent_color)

  // Canonical product tokens are invariant across tenant branding choices.
  const palette = dark ? {
    primary: '#C9FA00', primaryHover: '#D7FF45', primaryActive: '#B3DF00',
    actionText: '#08070C', primarySoft: 'rgba(201,250,0,.14)',
    surface: '#08070C', surface2: '#1B1920', surface3: '#25232A',
    surfaceElevated: '#1B1920', background: '#0D0B12',
    text: '#F5F5F0', textSecondary: '#D9D9D2', textMuted: '#A7A79F',
    textDisabled: '#77827B', border: '#354044', borderStrong: '#52605A',
  } : {
    primary: '#08070C', primaryHover: '#101416', primaryActive: '#101416',
    actionText: '#FFFFFF', primarySoft: 'rgba(8,7,12,.08)',
    surface: '#FFFFFF', surface2: '#F5F5F0', surface3: '#E7EBE2',
    surfaceElevated: '#FFFFFF', background: '#F5F5F0',
    text: '#08070C', textSecondary: '#454D4D', textMuted: '#68716C',
    textDisabled: '#A1A1AA', border: '#E7EBE2', borderStrong: '#C7D0C3',
  }

  root.style.setProperty('--av-primary', palette.primary)
  root.style.setProperty('--av-primary-hover', palette.primaryHover)
  root.style.setProperty('--av-primary-active', palette.primaryActive)
  root.style.setProperty('--av-primary-soft', palette.primarySoft)
  root.style.setProperty('--av-primary-soft-hover', dark ? 'rgba(201,250,0,.12)' : 'rgba(8,7,12,.12)')
  root.style.setProperty('--av-primary-subtle', dark ? 'rgba(201,250,0,.08)' : 'rgba(8,7,12,.04)')
  root.style.setProperty('--av-action-text', palette.actionText)
  root.style.setProperty('--av-accent', '#C9FA00')
  root.style.setProperty('--av-accent-soft', 'rgba(201,250,0,.18)')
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

  if (branding.border_radius) root.style.setProperty('--av-radius-md', { none: '0px', sm: '0.375rem', md: '0.5rem', lg: '0.75rem', xl: '1rem', '2xl': '1.25rem' }[branding.border_radius])

  root.dataset.brandTheme = branding.theme_mode
  root.dataset.theme = branding.theme_mode
  root.classList.toggle('dark', dark)
}

export function BrandingProvider({ children }: { children: ReactNode }) {
  const { staff } = useAuth()
  const businessId = useActiveBusinessId(staff)
  const [branding, setBranding] = useState<Branding>(DEFAULT_BRANDING)
  const [loading, setLoading] = useState(true)
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const saveTimeoutRef = useRef<Timeout | null>(null)
  const businessIdRef = useRef<string | null>(null)
  const brandingRef = useRef<Branding>(DEFAULT_BRANDING)

  useEffect(() => {
    let mounted = true
    if (saveTimeoutRef.current) clearTimeout(saveTimeoutRef.current)
    businessIdRef.current = businessId
    brandingRef.current = DEFAULT_BRANDING
    setBranding(DEFAULT_BRANDING)
    setError(null)

    if (!businessId) {
      setLoading(false)
      return () => { mounted = false }
    }

    setLoading(true)
    const loadBranding = async () => {
      try {
        const { data, error } = await supabase.from('business_branding').select('*').eq('business_id', businessId).maybeSingle()
        if (error && !['PGRST116', '404', '406'].includes(error.code || '')) throw error
        if (!mounted || businessIdRef.current !== businessId) return
        if (data) {
          let socialLinks = data.social_links
          if (typeof socialLinks === 'string') {
            try { socialLinks = JSON.parse(socialLinks) } catch { socialLinks = {} }
          }
          const next = { ...DEFAULT_BRANDING, ...data, font_family: 'Hanken Grotesk Variable', social_links: socialLinks || {} }
          brandingRef.current = next
          setBranding(next)
        } else {
          brandingRef.current = DEFAULT_BRANDING
          setBranding(DEFAULT_BRANDING)
        }
      } catch (err) {
        if (mounted && businessIdRef.current === businessId) {
          brandingRef.current = DEFAULT_BRANDING
          setBranding(DEFAULT_BRANDING)
          setError('Failed to load branding')
        }
        console.error('Error loading branding:', err)
      } finally {
        if (mounted && businessIdRef.current === businessId) setLoading(false)
      }
    }
    void loadBranding()
    return () => { mounted = false }
  }, [businessId])
  useEffect(() => { if (loading || typeof window === 'undefined') return; setThemeVariables(branding); const media = window.matchMedia('(prefers-color-scheme: dark)'); const onChange = () => { if (branding.theme_mode === 'system') setThemeVariables(branding) }; media.addEventListener?.('change', onChange); let favicon = document.querySelector<HTMLLinkElement>("link[rel='icon']"); if (!favicon) { favicon = document.createElement('link'); favicon.rel = 'icon'; document.head.appendChild(favicon) }; favicon.href = branding.favicon_url || '/favicon.svg'; return () => media.removeEventListener?.('change', onChange) }, [branding, loading])
  const saveBranding = useCallback(async (): Promise<boolean> => {
    if (saveTimeoutRef.current) { clearTimeout(saveTimeoutRef.current); saveTimeoutRef.current = null }
    const targetBusinessId = businessIdRef.current
    if (!targetBusinessId) return false
    const snapshot = brandingRef.current
    setSaving(true)
    setError(null)
    try {
      const { error } = await supabase.from('business_branding').upsert({ ...snapshot, business_id: targetBusinessId, updated_at: new Date().toISOString() })
      if (error) throw error
      return true
    } catch (err) {
      console.error('Error saving branding:', err)
      setError('Failed to save branding')
      return false
    } finally {
      setSaving(false)
    }
  }, [])
  const updateBranding = useCallback(async (updates: Partial<Branding>) => {
    const next = { ...brandingRef.current, ...updates }
    brandingRef.current = next
    setBranding(next)
    if (saveTimeoutRef.current) clearTimeout(saveTimeoutRef.current)
    saveTimeoutRef.current = setTimeout(() => { void saveBranding() }, 500)
  }, [saveBranding])
  const uploadLogo = useCallback(async (file: File, type: 'logo' | 'logo_dark' | 'favicon'): Promise<string | null> => {
    const targetBusinessId = businessIdRef.current
    if (!targetBusinessId) return null
    const rules = type === 'favicon' ? { maxBytes: 1 * 1024 * 1024, mimes: new Set(['image/png','image/x-icon','image/vnd.microsoft.icon']) } : { maxBytes: 5 * 1024 * 1024, mimes: new Set(['image/png','image/jpeg','image/webp']) }
    if (file.size <= 0 || file.size > rules.maxBytes || !rules.mimes.has(file.type)) {
      setError(type === 'favicon' ? 'Favicon must be a supported image under 1 MB.' : 'Logo must be PNG, JPEG or WebP under 5 MB.')
      return null
    }
    const assetName = type === 'logo' ? 'Primary logo' : type === 'logo_dark' ? 'Dark logo' : 'Favicon'
    try {
      const ext = file.type === 'image/jpeg' ? 'jpg' : file.type === 'image/webp' ? 'webp' : file.type.includes('icon') ? 'ico' : 'png'
      const fileName = `${targetBusinessId}/${type}/${crypto.randomUUID()}.${ext}`
      const { error: uploadError } = await supabase.storage.from('brand-assets').upload(fileName, file, { cacheControl: '3600', upsert: false, contentType: file.type })
      if (uploadError) { console.error('Error uploading logo:', uploadError); return null }

      const { data: previous } = await supabase.from('brand_assets')
        .select('id, version')
        .eq('business_id', targetBusinessId)
        .eq('name', assetName)
        .eq('asset_type', 'logo')
        .order('version', { ascending: false })
        .limit(1)
        .maybeSingle()
      const { data: urlData } = supabase.storage.from('brand-assets').getPublicUrl(fileName)
      const publicUrl = urlData.publicUrl
      const { error: assetError } = await supabase.from('brand_assets').insert({
        business_id: targetBusinessId,
        name: assetName,
        asset_type: 'logo',
        file_url: publicUrl,
        storage_path: fileName,
        file_size: file.size,
        mime_type: file.type,
        description: 'Uploaded from Brand Hub appearance settings',
        tags: [type],
        version: (previous?.version || 0) + 1,
        previous_version_id: previous?.id || null,
        is_primary: type === 'logo',
        approval_status: 'draft',
        license_status: 'unknown',
      })
      if (assetError) {
        await supabase.storage.from('brand-assets').remove([fileName])
        console.error('Error recording brand asset:', assetError)
        return null
      }

      const fieldMap = { logo: 'logo_url', logo_dark: 'logo_dark_url', favicon: 'favicon_url' } as const
      await updateBranding({ [fieldMap[type]]: publicUrl })
      const saved = await saveBranding()
      if (!saved) {
        await supabase.from('brand_assets').delete().eq('business_id', targetBusinessId).eq('file_url', publicUrl)
        await supabase.storage.from('brand-assets').remove([fileName])
        return null
      }
      return publicUrl
    } catch (err) {
      console.error('Error uploading logo:', err)
      return null
    }
  }, [updateBranding, saveBranding])
  const resetBranding = useCallback(async () => {
    const targetBusinessId = businessIdRef.current
    if (saveTimeoutRef.current) clearTimeout(saveTimeoutRef.current)
    if (targetBusinessId) {
      const { error: resetError } = await supabase.from('business_branding').delete().eq('business_id', targetBusinessId)
      if (resetError) { console.error('Error resetting branding:', resetError); throw resetError }
    }
    if (businessIdRef.current === targetBusinessId) {
      brandingRef.current = DEFAULT_BRANDING
      setBranding(DEFAULT_BRANDING)
    }
  }, [])
  return <BrandingContext.Provider value={{ branding, loading, saving, error, updateBranding, uploadLogo, resetBranding, saveBranding }}>{children}</BrandingContext.Provider>
}
export function useBranding() { const context = useContext(BrandingContext); if (!context) throw new Error('useBranding must be used within BrandingProvider'); return context }
