import { mkdtempSync, mkdirSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { describe, expect, it } from 'vitest'
import { validateFeatureCatalogue } from '../../../scripts/lib/featureCatalogueClaims'

const ROOT = process.cwd()

describe('feature catalogue claims', () => {
  const report = validateFeatureCatalogue(ROOT)

  it('names a registered route, a real tool and a seeded module for every available feature', () => {
    expect(report.failures).toEqual([])
    expect(report.rows.length).toBeGreaterThan(20)
  })

  it('never advertises a module the gate would block', () => {
    // Reports and Automations were labelled available while module_status.ready
    // was false, so RequireModule refused the route for every customer.
    expect(report.gated).toEqual([])
  })

  it('gives every available module a plan tier so entitlements can resolve', () => {
    expect(report.untiered).toEqual([])
  })

  it('fails when a route is not registered (negative control)', () => {
    const root = mkdtempSync(join(tmpdir(), 'catalogue-'))
    mkdirSync(join(root, 'src/lib'), { recursive: true })
    mkdirSync(join(root, 'supabase/migrations'), { recursive: true })
    writeFileSync(join(root, 'src/App.tsx'), 'export const App = () => null\n')
    writeFileSync(join(root, 'src/lib/useToolAccess.ts'), 'export const TOOLS = []\n')

    const broken = validateFeatureCatalogue(root)
    expect(broken.failures.length).toBeGreaterThan(0)
    expect(broken.failures[0].verdict).toContain('route not registered')
  })
})
