import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const read = (path: string) => readFileSync(new URL(path, import.meta.url), 'utf8')
const brandingContext = read('../../src/lib/BrandingContext.tsx')
const brandingSettings = read('../../src/pages/BrandingSettings.tsx')
const appearancePreferences = read('../../src/lib/appearancePreferences.ts')
const editorialStyles = read('../../src/styles/avenize-editorial-system.css')
const brandTokens = read('../../src/styles/avenize-brand.css')
const brandConstitution = read('../../src/styles/avenize-design-constitution.css')
const dashboard = read('../../src/pages/Dashboard.tsx')
const indexHtml = read('../../index.html')
const settings = read('../../src/pages/Settings.tsx')
const join = read('../../src/pages/Join.tsx')
const authCallback = read('../../src/pages/AuthCallback.tsx')

describe('Avenize brand-aware editorial system', () => {
  it('keeps the approved Avenize Obsidian and Electric Lime defaults', () => {
    expect(brandingContext).toContain("primary_color: '#08070C'")
    expect(brandingContext).toContain("accent_color: '#C9FA00'")
    expect(brandTokens).toContain('--av-product-obsidian: #08070C')
    expect(brandTokens).toContain('--av-product-lime: #C9FA00')
    expect(brandConstitution).toContain('--av-brand-navy: #08070C')
    expect(brandConstitution).toContain('--av-brand-gold: #C9FA00')
    expect(brandTokens).toContain('--av-font-family:')
  })

  it('maps workspace colors through semantic tokens and validates CSS colors', () => {
    expect(brandingContext).toContain('function safeColor')
    expect(brandingContext).toContain('CSS.supports(\'color\', candidate)')
    expect(brandingContext).toContain("'--av-tenant-primary'")
    expect(brandingContext).toContain("'--av-tenant-accent'")
    expect(brandingContext).toContain("'--av-primary-soft'")
    expect(brandingContext).toContain('color-mix(in srgb')
  })

  it('derives readable foreground text for custom primary colors', () => {
    expect(brandingContext).toContain('function readableTextColor')
    expect(brandingContext).toContain("'--av-theme-action-text', actionText")
    expect(brandingContext).toContain("'--av-on-primary': '--av-theme-action-text'")
  })

  it('provides a live preview and handles legacy RGB values in color inputs', () => {
    expect(brandingSettings).toContain('Live brand preview')
    expect(brandingSettings).toContain("label: 'Hanken Grotesk Variable (Avenize default)'")
    expect(brandingSettings).toContain('Your workspace metrics appear here.')
    expect(brandingSettings).not.toContain('₦24,800,000')
    expect(brandingSettings).toContain("branding.custom_tagline || 'Business, in sync.'")
    expect(brandingSettings).toContain('Recommended: 200x200px, PNG, JPEG or WebP')
    expect(brandingSettings).toContain('Branding could not be reset. Your saved settings have been retained.')
    expect(brandingSettings).toContain('function colorPickerValue')
    expect(brandingSettings).toContain("primary: '#08070C', accent: '#C9FA00'")
  })

  it('loads the warm editorial tokens and responsive bento primitives', () => {
    expect(editorialStyles).toContain('--av-editorial-canvas: #F5F5F0')
    expect(editorialStyles).toContain('.av-editorial-bento')
    expect(editorialStyles).toContain('.av-editorial-schedule-block')
    expect(editorialStyles).toContain('border-radius: var(--av-editorial-inner-radius)')
    expect(editorialStyles).toContain(':root[data-appearance-density="compact"]')
    expect(editorialStyles).toContain('@media (prefers-reduced-motion: reduce)')
  })

  it('applies the editorial treatment to the existing data-driven dashboard', () => {
    expect(dashboard).toContain('data-avenize-editorial="command-centre"')
    expect(editorialStyles).toContain('[data-avenize-editorial="command-centre"]')
  })
  it('persists the latest branding snapshot instead of stale render state', () => {
    expect(brandingContext).toContain('const brandingRef = useRef<Branding>(DEFAULT_BRANDING)')
    expect(brandingContext).toContain('const nextBranding = { ...brandingRef.current, ...updates }')
    expect(brandingContext).toContain('void persistBranding(nextBranding, businessId)')
  })

  it('cancels debounced branding writes when the tenant context changes or provider unmounts', () => {
    expect(brandingContext).toContain('if (saveTimeoutRef.current) clearTimeout(saveTimeoutRef.current)')
    expect(brandingContext).toContain('businessIdRef.current = businessId')
    expect(brandingContext).toContain('businessIdRef.current !== businessId')
  })

  it('clears the previous tenant brand before loading the next business', () => {
    const tenantLoadEffect = brandingContext.slice(
      brandingContext.indexOf('const businessId = staff?.business_id ?? null'),
      brandingContext.indexOf('const loadBranding = async () =>'),
    )
    expect(tenantLoadEffect).toContain('brandingRef.current = DEFAULT_BRANDING')
    expect(tenantLoadEffect).toContain('setBranding(DEFAULT_BRANDING)')
    expect(tenantLoadEffect).toContain('setThemeVariables(DEFAULT_BRANDING, DEFAULT_USER_APPEARANCE)')
  })

  it('prevents stale tenant loads and reset operations from restoring old branding', () => {
    expect(brandingContext).toContain('if (!mounted || businessIdRef.current !== businessId) return')
    expect(brandingContext).toContain('brandingRef.current = DEFAULT_BRANDING')
    expect(brandingContext).toContain('Failed to reset branding')
  })

  it('restores the canonical favicon when workspace branding has no custom favicon', () => {
    expect(brandingContext).toContain("favicon.href = branding.favicon_url || '/favicon.svg'")
  })

  it('keeps invite tokens out of persistent browser storage and accepts them after auth', () => {
    expect(join).not.toContain("localStorage.setItem('avenize_pending_invite'")
    expect(join).toContain("supabase.rpc('accept_invite'")
    expect(join).toContain('await refreshStaff()')
    expect(authCallback).toContain("const inviteToken = searchParams.get('token')")
    expect(authCallback).toContain("navigate(`/join/${encodeURIComponent(inviteToken)}`")
    expect(authCallback).toContain("membership === 'anonymous' && !activeSession")
  })

  it('publishes the canonical brand line consistently in search, social and structured metadata', () => {
    const canonicalTitle = 'Avenize — The Avenue for Business | The Business Operating System'
    expect(indexHtml).toContain(`<title>${canonicalTitle}</title>`)
    expect(indexHtml).toContain(`<meta name="title" content="${canonicalTitle}" />`)
    expect(indexHtml).toContain(`<meta property="og:title" content="${canonicalTitle}" />`)
    expect(indexHtml).toContain(`<meta name="twitter:title" content="${canonicalTitle}" />`)
    expect(indexHtml).toContain(`"name":"${canonicalTitle}"`)
    expect(indexHtml).toContain('<meta name="theme-color" content="#08070C" />')
  })

  it('keeps personal appearance separate and syncs preferences to the signed-in user', () => {
    expect(brandingContext).toContain("avenize.appearance.${userId}")
    expect(brandingContext).toContain(".from('user_locale')")
    expect(brandingContext).toContain('appearance_theme_mode')
    expect(brandingContext).toContain('appearanceUserId !== (staff?.user_id ?? null)')
    expect(brandingContext).toContain("'--av-tenant-primary', tenantPrimary")
    expect(brandingContext).toContain("'--av-user-accent', primary")
    expect(brandingContext).toContain('function accessibleAccent')
    expect(brandingContext).toContain('contrastRatio(candidate, surface) >= 4.5')
    expect(appearancePreferences).toContain("theme: 'workspace' | 'light' | 'dark' | 'system'")
    expect(appearancePreferences).toContain("borderRadius: 'workspace' | 'sm' | 'md' | 'lg' | 'xl'")
    expect(settings).toContain('Your appearance')
    expect(settings).toContain('These do not change your company branding')
    expect(settings).toContain('Synced to your account')
    expect(settings).toContain('Interface density')
    expect(settings).toContain('Corner radius')
    expect(settings).toContain('Reduce motion')
    expect(brandingContext).toContain('appearanceReady: boolean')
    expect(settings.match(/disabled=\{!appearanceReady\}/g)).toHaveLength(6)
    expect(settings).toContain('text contrast is adjusted automatically')
  })

})
