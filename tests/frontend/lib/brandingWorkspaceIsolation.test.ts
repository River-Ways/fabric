import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..')
const branding = readFileSync(resolve(root, 'src/lib/BrandingContext.tsx'), 'utf8')

describe('branding operations stay bound to their initiating workspace', () => {
  it('captures the workspace before an asynchronous logo upload', () => {
    expect(branding).toContain("const uploadLogo = useCallback(async (file: File, type: 'logo' | 'logo_dark' | 'favicon')")
    expect(branding).toContain('const businessId = businessIdRef.current')
    expect(branding).toContain('const fileName = `${businessId}/${type}/${crypto.randomUUID()}.${ext}`')
  })

  it('refuses to attach a completed upload after the active workspace changes', () => {
    expect(branding).toContain('if (businessIdRef.current !== businessId)')
    expect(branding).toContain('Workspace changed during upload. Please upload the asset again.')
  })

  it('binds reset deletion to the workspace captured when reset began', () => {
    expect(branding).toContain('const businessId = businessIdRef.current; if (saveTimeoutRef.current)')
    expect(branding).toContain(".delete().eq('business_id', businessId)")
  })
  it('serializes branding writes and reset deletion to prevent late-save resurrection', () => {
    expect(branding).toContain('saveQueueRef = useRef<Promise<void>>(Promise.resolve())')
    expect(branding).toContain('const write = saveQueueRef.current.catch(() => undefined).then(async () =>')
    expect(branding).toContain('const deletion = saveQueueRef.current.catch(() => undefined).then(async () =>')
    expect(branding).toContain('Serialize reset after any already-started save')
  })

  it('keeps tenant palette values outside the Avenize product token namespace', () => {
    expect(branding).toContain("root.style.setProperty('--av-tenant-primary', branding.primary_color)")
    expect(branding).toContain("root.style.setProperty('--av-tenant-accent', branding.accent_color)")
    expect(branding).toContain("root.style.setProperty('--av-tenant-background', branding.background_color)")
    expect(branding).toContain("root.style.setProperty('--av-tenant-surface', branding.surface_color)")
    expect(branding).toContain("root.style.setProperty('--av-tenant-text', branding.text_color)")
    expect(branding).toContain("root.style.setProperty('--av-tenant-dark-primary', branding.dark_primary_color)")
    expect(branding).toContain("root.style.setProperty('--av-primary', palette.primary)")
    expect(branding).toContain("root.style.setProperty('--av-accent', '#C6F36A')")
    expect(branding).not.toContain("root.style.setProperty('--av-primary', primary)")
    expect(branding).not.toContain("root.style.setProperty('--av-accent', accent)")
  })

  it('keeps the Avenize product palette stable in both theme modes', () => {
    expect(branding).toContain("primary: '#171D20'")
    expect(branding).toContain("primary: '#C6F36A'")
    expect(branding).toContain("root.style.setProperty('--avenize-primary', palette.primary)")
    expect(branding).toContain("root.style.setProperty('--av-on-primary', palette.actionText)")
    expect(branding).toContain('Hanken Grotesk Variable')
  })

  it('announces the account control as a popup menu', () => {
    const shell = readFileSync(resolve(root, 'src/components/Shell.tsx'), 'utf8')
    expect(shell).toContain("aria-label={`${staff?.full_name ?? staff?.name ?? 'User'} account menu`}")
    expect(shell).toContain('aria-controls="shell-user-menu" aria-expanded={userMenuOpen}')
    expect(shell).toContain('if (sidebarCollapsed) setSidebarCollapsed(false)')
    expect(shell).toContain('{userMenuOpen && (')
  })

  it('uses workspace contrast for the Ask Avenize primary action', () => {
    const shell = readFileSync(resolve(root, 'src/components/Shell.tsx'), 'utf8')
    expect(shell).toContain('av-ask-button rounded-xl px-4 min-h-10 text-sm font-semibold text-[var(--av-on-primary)]')
    expect(shell).not.toMatch(/av-ask-button[^"]*text-white/)
  })

  it('uses the contrast foreground selected for the active workspace primary colour', () => {
    const appStyles = readFileSync(resolve(root, 'src/styles/app-brand-overrides.css'), 'utf8')
    expect(appStyles).toContain('color: var(--av-on-primary, #FFFFFF)')
    expect(appStyles).not.toMatch(/background-color: var\\(--av-primary\\);[\\s\\S]{0,100}color: #fff/)
  })

})
