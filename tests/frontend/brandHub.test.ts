import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const hub = readFileSync(resolve(process.cwd(), 'src/pages/BrandHub.tsx'), 'utf8')
const app = readFileSync(resolve(process.cwd(), 'src/App.tsx'), 'utf8')
const context = readFileSync(resolve(process.cwd(), 'src/lib/BrandingContext.tsx'), 'utf8')
const migration = readFileSync(resolve(process.cwd(), 'supabase/migrations/20261119210000_brand_hub_foundation.sql'), 'utf8')

describe('Brand Hub', () => {
  it('uses the active business and role-scoped manager capabilities', () => {
    expect(hub).toContain('useBusiness()')
    expect(hub).toContain(".eq('business_id', activeBusinessId)")
    expect(hub).toContain("['owner', 'manager', 'group_owner', 'group_admin']")
  })

  it('uploads versioned assets to the active business prefix and queues approval', () => {
    expect(hub).toContain("activeBusinessId + '/' + crypto.randomUUID()")
    expect(hub).toContain("approval_status: 'draft'")
    expect(hub).toContain('previous_version_id: previous?.id || null')
    expect(hub).toContain('license_status: \'unknown\'')
    expect(hub).toContain('file.size > 10 * 1024 * 1024')
  })

  it('tracks approvals, rights and accessible contrast', () => {
    expect(hub).toContain("approval_status: status")
    expect(hub).toContain('license_status: status')
    expect(hub).toContain('contrast >= 4.5')
    expect(hub).toContain('rejection_reason: reason')
  })

  it('keeps Avenize product chrome on the canonical master palette', () => {
    expect(hub).toContain("['Obsidian','#08070C']")
    expect(hub).toContain("['Electric Lime','#C9FA00']")
    expect(hub).toContain("['Soft White','#F5F5F0']")
  })

  it('routes the existing branding entry to Brand Hub and preserves appearance settings', () => {
    expect(app).toContain('<Route path="branding" element={guarded(<BrandHub />)} />')
    expect(app).toContain('<Route path="branding/settings" element={guarded(<BrandingSettings />)} />')
  })

  it('persists brand voice and messaging fields', () => {
    expect(context).toContain('brand_voice: string | null')
    expect(context).toContain('brand_guidelines: string | null')
    expect(context).toContain('messaging_pillars: string[]')
  })

  it('removes permissive legacy write policies and scopes storage to brand admins', () => {
    expect(migration).toContain('DROP POLICY IF EXISTS "Brand assets same business"')
    expect(migration).toContain('DROP POLICY IF EXISTS brand_assets_member_write ON storage.objects')
    expect(migration).toContain('brand_assets_storage_manage_roles')
    expect(migration).toContain("ab.access_role IN ('owner', 'manager', 'group_owner', 'group_admin')")
  })
})
