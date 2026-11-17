import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

// Regression: the onboarding theme step was a required step whose choice went
// nowhere. It wrote `avenize_theme_bg` / `avenize_theme_text` to localStorage,
// and nothing in the codebase ever read those keys, so the customer's explicit
// choice was silently discarded while the real theme column
// (business_branding.theme_mode) sat unused. These assertions fail against that
// code and pass once the choice is persisted to the real authority.
const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..')
const onboarding = readFileSync(resolve(root, 'src/pages/Onboarding.tsx'), 'utf8')
const branding = readFileSync(resolve(root, 'src/lib/BrandingContext.tsx'), 'utf8')

describe('onboarding theme choice is persisted to the real theme authority', () => {
  it('no longer writes the dead localStorage theme keys', () => {
    expect(onboarding).not.toContain('avenize_theme_bg')
    expect(onboarding).not.toContain('avenize_theme_text')
  })

  it('persists theme_mode to business_branding', () => {
    expect(onboarding).toContain('business_branding')
    expect(onboarding).toContain('theme_mode')
    expect(onboarding).toMatch(/upsert\(\{[^}]*theme_mode:\s*selectedTheme/s)
  })

  it('offers exactly the theme modes the database accepts', () => {
    // business_branding.theme_mode CHECK (theme_mode IN ('light','dark','system'))
    for (const mode of ['light', 'dark', 'system']) {
      expect(onboarding).toContain(`id: '${mode}'`)
    }
    expect(onboarding).not.toMatch(/id:\s*'(midnight|slate|cloud)'/)
  })

  it('persists through a path the owner is authorised to write', () => {
    // The write is keyed on the business the RPC just created, and a failure is
    // non-fatal so onboarding still completes.
    expect(onboarding).toMatch(/business_id:\s*businessId/)
    expect(onboarding).toMatch(/Could not persist theme choice/)
  })

  it('BrandingContext remains the single reader of theme_mode', () => {
    expect(branding).toContain('theme_mode')
    expect(branding).toMatch(/classList\.toggle\('dark'/)
  })
})
