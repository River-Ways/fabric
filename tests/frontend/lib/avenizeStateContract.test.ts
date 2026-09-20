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

  it('does not expose a competing default-exported state component', () => {
    const source = readFileSync(join(SRC, 'components', 'AvenizeState.tsx'), 'utf8')
    expect(source).toMatch(/export\s+function\s+StateSkeleton\s*\(/)
    // StateSkeleton is a named-only export; a default added for it would let
    // `import AvenizeState` silently resolve to the skeleton.
    expect(source).not.toMatch(/export\s+default\s+StateSkeleton/)
  })
})