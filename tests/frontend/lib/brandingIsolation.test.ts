import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const source = readFileSync(resolve(process.cwd(), 'src/lib/BrandingContext.tsx'), 'utf8')

describe('workspace branding isolation contract', () => {
  it('clears the previous workspace theme when the active business changes or signs out', () => {
    expect(source).toContain('const nextBusinessId = staff?.business_id ?? null')
    expect(source).toContain('businessIdRef.current = nextBusinessId')
    expect(source).toContain('brandingRef.current = DEFAULT_BRANDING')
    expect(source).toContain('setThemeVariables(DEFAULT_BRANDING)')
    expect(source).toContain('if (!nextBusinessId)')
  })

  it('does not let a previous workspace save overwrite the active workspace status', () => {
    expect(source).toContain('if (businessIdRef.current === businessId) setError(\'Failed to save branding\')')
    expect(source).toContain('if (businessIdRef.current === businessId) setSaving(false)')
    expect(source).toContain('setError(null); setSaving(false); if (typeof window !== \'undefined\') setThemeVariables(DEFAULT_BRANDING)')
  })

  it('restores the Avenize favicon when a workspace has no custom favicon', () => {
    expect(source).toContain("favicon.href = branding.favicon_url || '/favicon.svg'")
  })

  it('builds a valid soft primary token from RGB and hex theme colors', () => {
    expect(source).toContain("'--av-primary-soft', `color-mix(in srgb, ${primary} 10%, transparent)`")
  })

  it('binds each logo upload to the workspace that started it', () => {
    expect(source).toContain('const businessId = businessIdRef.current')
    expect(source).toContain('${businessId}/${type}/${crypto.randomUUID()}')
    expect(source).toContain('if (businessIdRef.current !== businessId) return null')
  })

  it('surfaces storage upload failures instead of silently returning null', () => {
    expect(source).toContain("setError('Failed to upload brand asset')")
    expect(source).toContain("catch (err) { console.error('Error uploading logo:', err); setError('Failed to upload brand asset'); return null }")
  })
  
  it('deletes branding only for the workspace captured when reset began', () => {
    expect(source).toContain('const businessId = businessIdRef.current')
    expect(source).toContain(".delete().eq('business_id', businessId)")
    expect(source).not.toContain(".delete().eq('business_id', businessIdRef.current)")
  })

})
