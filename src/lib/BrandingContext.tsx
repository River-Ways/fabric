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
  // A workspace that has not customised inherits avenize's own identity, so an
  // un-branded workspace renders as avenize rather than as neutral grey. These
  // values seed the branding editor; they are never written to --av-* tokens.
  primary_color: '#08070C', accent_color: '#C9FA00',
  background_color: '#FAFAF8', surface_color: '#FFFFFF', text_color: '#08070C',
  dark_primary_color: '#C9FA00', dark_accent_color: '#F6F5F1', dark_background_color: '#08070C', dark_surface_color: '#12111A', dark_text_color: '#F6F5F1',
  theme_mode: 'system', border_radius: 'lg', font_family: 'default', button_style: 'rounded',
  website: null, phone: null, email: null, address: null, social_links: {},
}

type BrandingContextType = { branding: Branding; loading: boolean; saving: boolean; error: string | null; updateBranding: (updates: Partial<Branding>) => Promise<void>; uploadLogo: (file: File, type: 'logo' | 'logo_dark' | 'favicon') => Promise<string | null>; resetBranding: () => Promise<void>; saveBranding: () => Promise<void> }
type Timeout = ReturnType<typeof setTimeout>
const BrandingContext = createContext<BrandingContextType | undefined>(undefined)

/**
 * Apply WORKSPACE branding.
 *
 * Hard boundary (AVENIZE-BRAND-CONSTITUTION §7):
 *   - avenize's product identity is immutable. This function never writes a
 *     single identity token (`--av-primary`, `--av-surface`, `--av-text`,
 *     `--av-border`, `--av-wordmark-color`, `--av-motif-color`, `--av-bg`,
 *     `--av-on-primary`, `--av-accent-fill`, `--av-accent-on-fill`). Those are
 *     owned exclusively by avenize-design-constitution.css.
 *   - A workspace may contribute an ACCENT and its own logo/name, exposed as
 *     `--av-workspace-*`. Surfaces that intentionally show the customer's brand
 *     (branding preview, documents, invoices) opt into those tokens.
 *   - Appearance (light/dark/system) is the USER's, owned by AppearanceContext.
 *     Workspace branding must not set `data-theme`.
 *   - With no business loaded (public site, login) nothing is applied at all.
 */
function applyWorkspaceBranding(branding: Branding, active: boolean) {
  if (typeof document === 'undefined') return
  const root = document.documentElement
  const workspaceTokens = [
    '--av-workspace-accent', '--av-workspace-accent-soft', '--av-workspace-surface',
    '--av-workspace-radius', '--av-workspace-font',
  ]

  if (!active) {
    workspaceTokens.forEach((name) => root.style.removeProperty(name))
    delete root.dataset.workspaceBrand
    return
  }

  const dark = root.getAttribute('data-theme') === 'dark'
  const accent = (dark ? branding.dark_primary_color : branding.primary_color) || branding.primary_color
  root.style.setProperty('--av-workspace-accent', accent)
  root.style.setProperty('--av-workspace-accent-soft', `color-mix(in srgb, ${accent} 12%, transparent)`)
  if (branding.surface_color) root.style.setProperty('--av-workspace-surface', branding.surface_color)
  if (branding.border_radius) {
    root.style.setProperty('--av-workspace-radius', {
      none: '0px', sm: '0.375rem', md: '0.5rem', lg: '0.75rem', xl: '1rem', '2xl': '1.25rem',
    }[branding.border_radius] ?? '0.5rem')
  }
  if (branding.font_family && branding.font_family !== 'default') {
    root.style.setProperty('--av-workspace-font', branding.font_family)
  } else {
    root.style.removeProperty('--av-workspace-font')
  }
  root.dataset.workspaceBrand = 'active'
}

export function BrandingProvider({ children }: { children: ReactNode }) {
  const { staff } = useAuth(); const [branding, setBranding] = useState<Branding>(DEFAULT_BRANDING); const [loading, setLoading] = useState(true); const [saving, setSaving] = useState(false); const [error, setError] = useState<string | null>(null); const [customised, setCustomised] = useState(false); const saveTimeoutRef = useRef<Timeout | null>(null); const businessIdRef = useRef<string | null>(null)
  useEffect(() => { let mounted = true; const loadBranding = async () => { if (!staff?.business_id) { if (mounted) setLoading(false); return }; businessIdRef.current = staff.business_id; setLoading(true); try { const { data, error } = await supabase.from('business_branding').select('*').eq('business_id', staff.business_id).maybeSingle(); if (error && !['PGRST116','404','406'].includes(error.code || '')) console.warn('Branding not available:', error.message); if (!mounted) return; if (data) { let socialLinks = data.social_links; if (typeof socialLinks === 'string') { try { socialLinks = JSON.parse(socialLinks) } catch { socialLinks = {} } }; setBranding({ ...DEFAULT_BRANDING, ...data, social_links: socialLinks || {} }); if (mounted) setCustomised(true) } else { setBranding(DEFAULT_BRANDING); if (mounted) setCustomised(false) } } catch (err) { if (mounted) setError('Failed to load branding'); console.error('Error loading branding:', err) } finally { if (mounted) setLoading(false) } }; void loadBranding(); return () => { mounted = false } }, [staff?.business_id])
  useEffect(() => { if (loading || typeof window === 'undefined') return; const hasBusiness = Boolean(businessIdRef.current); applyWorkspaceBranding(branding, hasBusiness && customised); const media = window.matchMedia('(prefers-color-scheme: dark)'); const onChange = () => applyWorkspaceBranding(branding, hasBusiness && customised); media.addEventListener?.('change', onChange); if (branding.favicon_url) { let favicon = document.querySelector<HTMLLinkElement>("link[rel='icon']"); if (!favicon) { favicon = document.createElement('link'); favicon.rel = 'icon'; document.head.appendChild(favicon) }; favicon.href = branding.favicon_url }; return () => media.removeEventListener?.('change', onChange) }, [branding, loading, customised])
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
