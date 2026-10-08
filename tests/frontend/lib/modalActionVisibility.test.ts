import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const read = (p: string) => readFileSync(resolve(__dirname, '../../../', p), 'utf8')

/**
 * Regression guard for the "primary action is missing while Cancel is visible"
 * defect class.
 *
 * Two independent causes were found:
 * 1. A `transform` on an ancestor of an inline `position: fixed` dialog. The
 *    route-enter motion ran on `#root` and on `<main>`, so a dialog opened
 *    during the transition was clipped by a containing block it never expected.
 * 2. Hand-rolled modal footers with no scroll containment, so the actions
 *    scrolled away with the form body.
 *
 * These assertions fail if either cause is reintroduced.
 */
describe('modal action visibility contract', () => {
  it('never puts a transform on the route-enter container', () => {
    const css = read('src/styles/avenize-design-constitution.css')
    expect(css).toMatch(/\.av-route-enter\s*\{\s*transform:\s*none\s*!important;\s*\}/)
  })

  it('keeps the route-enter motion applied so the fix is not a silent removal', () => {
    // The class must still be applied by the runtime; only its transform is
    // neutralised. If the class stops being applied the motion was deleted
    // rather than made safe.
    const runtime = read('src/components/GlobalOrganismRuntime.tsx')
    expect(runtime).toContain("classList.add('av-route-enter')")
    const motion = read('src/components/PremiumMotion.tsx')
    expect(motion).toContain("classList.add('av-route-enter')")
  })

  it('provides a single canonical action footer primitive', () => {
    const footer = read('src/components/ui/avenize-action-footer.tsx')
    expect(footer).toContain('export function AvenizeActionFooter')
    // Loading and disabled must keep the action announced, never hidden.
    expect(footer).toContain('aria-busy')
    expect(footer).toContain('aria-disabled')
    // Narrow screens stack the actions rather than clipping the primary.
    const css = read('src/styles/avenize-design-constitution.css')
    expect(css).toMatch(/\.av-action-footer-actions\s*\{[^}]*flex-direction:\s*column-reverse/)
  })

  it.each([
    ['src/pages/Organization.tsx', 'Add Department'],
    ['src/pages/Departments.tsx', 'Add Team'],
  ])('%s uses the overlay and action footer primitives', (file) => {
    const page = read(file)
    expect(page).toContain('AvenizeOverlay')
    expect(page).toContain('AvenizeActionFooter')
    // The raw overlay pattern is what let the footer scroll out of reach.
    expect(page).not.toMatch(/fixed inset-0[^"']*\bz-50\b/)
  })

  it('contains the dialog body so the footer cannot scroll away', () => {
    for (const file of ['src/pages/Organization.tsx', 'src/pages/Departments.tsx']) {
      const page = read(file)
      expect(page).toContain('overflow-y-auto')
      expect(page).toContain('av-modal-panel')
    }
  })
})
