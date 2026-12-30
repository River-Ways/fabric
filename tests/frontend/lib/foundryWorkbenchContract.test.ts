import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const read = (path: string) => readFileSync(resolve(path), 'utf8')

describe('Avenize Foundry access boundary', () => {
  it('is nested only inside the authenticated Riverways Admin control plane', () => {
    const app = read('src/App.tsx')
    const admin = read('src/pages/RiverwaysAdmin.tsx')

    expect(app).toContain('<Route path="/riverways-admin" element={guarded(<RequireAuth><RiverwaysAdmin /></RequireAuth>)} />')
    expect(app).not.toContain('<Route path="/foundry"')
    expect(admin).toContain("import FoundryWorkbench from '../components/riverways/FoundryWorkbench'")
    expect(admin).toContain("type Section = 'operations' | 'governance' | 'foundry'")
    expect(admin).toContain("{section === 'foundry' && <FoundryWorkbench />}")
  })

  it('requires the River Ways server-side allowlist before rendering admin sections', () => {
    const admin = read('src/pages/RiverwaysAdmin.tsx')
    const auth = read('src/lib/riverwaysAdmin.ts')

    expect(auth).toContain("supabase.rpc('is_riverways_admin')")
    expect(auth).toContain('if (error) return false')
    expect(admin).toContain('const ok = await isRiverwaysAdmin()')
    expect(admin).toContain('if (!authorized) return')
    expect(admin.indexOf('if (!authorized) return')).toBeLessThan(admin.indexOf('<FoundryWorkbench />'))
  })

  it('is a navigation and evidence surface, not a production mutation console', () => {
    const workbench = read('src/components/riverways/FoundryWorkbench.tsx')

    expect(workbench).toContain('Internal Engineering')
    expect(workbench).toContain('pull/1220')
    expect(workbench).toContain('FOUNDRY_FEATURE_WORK_ITEM_TEMPLATE.md')
    expect(workbench).toContain('FOUNDRY_RISK_BASED_TEST_STRATEGY.md')
    expect(workbench).toContain('FOUNDRY_RELEASE_CERTIFICATION_TEMPLATE.md')
    expect(workbench).toContain('It does not execute deployments')
    expect(workbench).not.toContain('from(\'businesses\')')
    expect(workbench).not.toContain('supabase.rpc(')
    expect(workbench).not.toContain('GenUI.runAction')
  })
})
