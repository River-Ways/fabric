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

/**
 * Migration coverage: the hand-rolled footers listed below were moved onto the
 * canonical primitives. These assertions lock the structural guarantee
 * (header -> scrollable body -> pinned footer) so a future edit cannot quietly
 * return a page to the raw pattern that let the action scroll out of reach.
 */
describe('modal action footer migration', () => {
  // Fully converted: no raw overlay remains on the page at all.
  const FULLY_CONVERTED = [
    'src/pages/LeaveManagement.tsx',
    'src/pages/ExpenseClaims.tsx',
    'src/pages/Announcements.tsx',
    'src/pages/AssetManagement.tsx',
  ]

  // Converted action dialogs. These pages also render a read-only detail
  // viewer that carries no actions, so a raw overlay legitimately remains;
  // what must be true is that no action row does.
  const ACTION_MODALS_CONVERTED = [
    'src/pages/ProjectsNigeria.tsx',
    'src/pages/FinanceNigeria.tsx',
  ]

  // Found by a repo-wide sweep for the same hand-rolled shape. Each had an
  // uncapped panel, which is the defect: a long form grows the panel past the
  // viewport and the submit button becomes unreachable.
  const SWEEP_CONVERTED = [
    'src/pages/Budgets.tsx',
    'src/components/BetaFeedbackButton.tsx',
  ]

  // Short form, so no scroll region was needed; it was only missing the cap
  // that keeps the action on screen when the keyboard shrinks the viewport.
  const CAPPED_ONLY = [
    'src/components/DecisionReviewCard.tsx',
  ]

  const RAW_OVERLAY_FILES = [...FULLY_CONVERTED, ...ACTION_MODALS_CONVERTED, ...SWEEP_CONVERTED]

  const MODAL_SHELL_FILES = [
    'src/pages/PropertyOwners.tsx',
    'src/pages/LeaseManagement.tsx',
    'src/pages/PropertySales.tsx',
    'src/pages/PurchaseOrders.tsx',
    'src/pages/ElectronicSignatures.tsx',
    'src/pages/MaintenanceRequests.tsx',
    'src/pages/Services.tsx',
    'src/pages/DocumentsHub.tsx',
  ]

  it.each(FULLY_CONVERTED)('%s no longer hand-rolls its overlay or footer', (file) => {
    const page = read(file)
    expect(page).toContain('AvenizeOverlay')
    expect(page).toContain('AvenizeActionFooter')
    // The raw overlay is what bypassed the modal layer and lost containment.
    expect(page).not.toMatch(/fixed inset-0[^"']*\bz-50\b/)
    // No left-over hand-rolled action row.
    expect(page).not.toContain('className="flex gap-3 pt-4"')
  })

  it.each(ACTION_MODALS_CONVERTED)('%s no longer hand-rolls an action row', (file) => {
    const page = read(file)
    expect(page).toContain('AvenizeActionFooter')
    expect(page).not.toContain('className="flex gap-3 pt-4"')
    // Every converted action dialog must be a real modal with a scroll body.
    expect(page).toContain('av-modal-panel')
    expect(page).toContain('min-h-0 flex-1 overflow-y-auto')
  })

  it.each(SWEEP_CONVERTED)('%s no longer hand-rolls an action row', (file) => {
    const page = read(file)
    expect(page).toContain('AvenizeActionFooter')
    expect(page).not.toContain('className="flex gap-3 pt-4"')
    expect(page).not.toContain('className="flex justify-end gap-3 pt-4"')
    expect(page).toContain('av-modal-panel')
    expect(page).toContain('min-h-0 flex-1 overflow-y-auto')
  })

  it.each(CAPPED_ONLY)('%s keeps its action on screen for long content', (file) => {
    // No footer primitive needed on a short form, but the panel must still be
    // capped: without a max-height the dialog overflows a shrunken viewport and
    // the action leaves the screen.
    const page = read(file)
    const capped = /max-h-\[8[05]vh\]/.test(page) || page.includes('av-modal-panel')
    expect(capped, `${file} must cap its panel`).toBe(true)
    expect(page).toContain('overflow-y-auto')
  })

  it.each(RAW_OVERLAY_FILES)('%s scrolls the body, not the actions', (file) => {
    const page = read(file)
    expect(page).toContain('av-modal-panel')
    expect(page).toContain('min-h-0 flex-1')
    expect(page).toContain('overflow-y-auto')
  })

  it.each(MODAL_SHELL_FILES)('%s passes its actions through the footer slot', (file) => {
    const page = read(file)
    expect(page).toContain('AvenizeActionFooter')
    expect(page).toContain('footer={')
    expect(page).not.toContain('className="flex gap-3 pt-4"')
  })

  it('keeps the footer outside the scroll region in the Modal shell', () => {
    // The footer must stay a sibling of the scroll container. If it moved back
    // inside `overflow-y-auto` it would scroll away with the form body again.
    const modal = read('src/components/Modal.tsx')
    expect(modal).toContain('footer?:')
    expect(modal).toMatch(/min-h-0 overflow-y-auto">\{children\}<\/div>/)
    expect(modal).toMatch(/\{footer && <div className="border-t border-\[var\(--av-border\)\]">\{footer\}<\/div>\}/)
  })

  it('submits the form the footer action belongs to', () => {
    // The footer sits outside its form, so the submit action has to name the
    // form explicitly. Without `form` the primary button would do nothing.
    for (const file of [...RAW_OVERLAY_FILES, ...MODAL_SHELL_FILES]) {
      const page = read(file)
      for (const m of page.matchAll(/form: '([^']+)'/g)) {
        expect(page, `${file} names form ${m[1]}`).toContain(`id="${m[1]}"`)
      }
    }
  })
})
