import { describe, expect, it } from 'vitest'
import { readFileSync, readdirSync, statSync } from 'node:fs'
import { join } from 'node:path'

// Regression guard for the Cloudflare build failure where nine pages imported
// AvenizeState as a default export after the `export default` line had been
// dropped, producing TS2613 and failing `npm run build` (which is the first
// command in the Cloudflare deploy script).
//
// tsc catches this, but only once you run the build. This test makes the
// module contract explicit so the failure is attributed to the module rather
// than to nine unrelated call sites.
const ROOT = join(__dirname, '..', '..', '..')
const SRC = join(ROOT, 'src')

function walk(dir: string): string[] {
  return readdirSync(dir).flatMap((entry) => {
    const full = join(dir, entry)
    if (statSync(full).isDirectory()) return walk(full)
    return full.endsWith('.tsx') || full.endsWith('.ts') ? [full] : []
  })
}

describe('AvenizeState module contract', () => {
  it('exports a default so `import AvenizeState from ...` resolves', () => {
    const source = readFileSync(join(SRC, 'components', 'AvenizeState.tsx'), 'utf8')
    expect(source).toMatch(/export\s+default\s+AvenizeState/)
  })

  it('also exports the name bound by the default export', () => {
    const source = readFileSync(join(SRC, 'components', 'AvenizeState.tsx'), 'utf8')
    expect(source).toMatch(/export\s+function\s+AvenizeState\s*\(/)
  })

  it('every default import of AvenizeState targets a module with a default export', () => {
    const consumers = walk(SRC).filter((file) =>
      /import\s+AvenizeState\s+from\s+['"][^'"]*AvenizeState['"]/.test(readFileSync(file, 'utf8')),
    )
    expect(consumers.length).toBeGreaterThan(0)

    const module = readFileSync(join(SRC, 'components', 'AvenizeState.tsx'), 'utf8')
    const hasDefault = /export\s+default\s+AvenizeState/.test(module)
    // Report the offending importers, not just a bare boolean, so a future
    // breakage names the pages that would fail the build.
    expect(hasDefault ? [] : consumers).toEqual([])
  })

  it('defines the complete interaction state vocabulary', () => {
    const source = readFileSync(join(SRC, 'components', 'AvenizeState.tsx'), 'utf8')
    for (const state of ['loading', 'first-use', 'empty', 'refreshing', 'saving', 'success', 'error', 'warning', 'partial', 'offline', 'reconnecting', 'permission', 'not-found', 'no-results', 'filtered-empty', 'searching', 'disabled', 'confirming']) {
      expect(source).toContain(`| '${state}'`)
      expect(source).toMatch(new RegExp(`  ['\\"]?${state}['\\"]?:`))
    }
  })

  it('does not create inert state actions and gives skeletons an accessible status', () => {
    const source = readFileSync(join(SRC, 'components', 'AvenizeState.tsx'), 'utf8')
    expect(source).toMatch(/onClick: \(\) => void/)
    expect(source).toMatch(/role="status" aria-label=\{label\} aria-busy="true"/)
    expect(source).toMatch(/aria-hidden="true">\{children\}/)
  })

  it('wires offline and reconnecting feedback into the workspace shell', () => {
    const shell = readFileSync(join(SRC, 'components', 'Shell.tsx'), 'utf8')
    const banner = readFileSync(join(SRC, 'components', 'NetworkStatusBanner.tsx'), 'utf8')
    expect(shell).toContain('NetworkStatusBanner')
    expect(banner).toContain("window.addEventListener('offline'")
    expect(banner).toContain("window.addEventListener('online'")
    expect(banner).toContain("window.removeEventListener('offline'")
    expect(banner).toContain("window.removeEventListener('online'")
    expect(banner).toContain("kind={isOffline ? 'offline' : 'reconnecting'}")
  })

  it('provides recoverable payroll and accounting data states', () => {
    const payroll = readFileSync(join(SRC, 'pages', 'Payroll.tsx'), 'utf8')
    const accounting = readFileSync(join(SRC, 'pages', 'Accounting.tsx'), 'utf8')
    expect(payroll).toContain("setLoadError('Payroll runs could not be loaded.")
    expect(payroll).toContain('kind="error" title="Payroll is unavailable"')
    expect(payroll).toContain('kind="first-use" title="No payroll runs yet"')
    expect(accounting).toContain('kind="error" title="Accounting is unavailable"')
    expect(accounting).toContain('kind="loading" title="Preparing your accounting ledger"')
  })

  it('does not show false zero totals when people overview queries fail', () => {
    const source = readFileSync(join(SRC, 'pages', 'HumanResources.tsx'), 'utf8')
    expect(source).toContain('const failed = [staffRes, leaveRes, recruitmentRes, contractRes].some(result => result.error)')
    expect(source).toContain('kind="error" title="People overview is unavailable"')
    expect(source).toContain('kind="loading" title="Preparing your people overview"')
  })

  it('distinguishes empty search results from active filters across business surfaces', () => {
    for (const page of ['CRM.tsx', 'Leads.tsx', 'ProjectsNigeria.tsx']) {
      const source = readFileSync(join(SRC, 'pages', page), 'utf8')
      expect(source).toContain("'filtered-empty'")
    }
  })

  it('does not expose a competing default-exported state component', () => {
    const source = readFileSync(join(SRC, 'components', 'AvenizeState.tsx'), 'utf8')
    expect(source).toMatch(/export\s+function\s+StateSkeleton\s*\(/)
    // StateSkeleton is a named-only export; a default added for it would let
    // `import AvenizeState` silently resolve to the skeleton.
    expect(source).not.toMatch(/export\s+default\s+StateSkeleton/)
  })
})