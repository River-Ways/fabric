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
})
