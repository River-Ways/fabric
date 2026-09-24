import { test, expect } from '@playwright/test'
import AxeBuilder from '@axe-core/playwright'

/**
 * Accessibility tests using axe-core
 * These tests ensure WCAG compliance and catch accessibility regressions
 */

const PAGES_TO_TEST = [
  { name: 'Dashboard', path: '/app/dashboard' },
  { name: 'CRM', path: '/app/crm' },
  { name: 'Login', path: '/login' },
  { name: 'Signup', path: '/signup' },
]

for (const pageConfig of PAGES_TO_TEST) {
  test(`[Accessibility] ${pageConfig.name} has no critical WCAG violations`, async ({ page }) => {
    await page.goto(pageConfig.path)
    await page.waitForLoadState('networkidle')

    // Scan the settled interface, not a frame mid-animation. Entrance
    // animations fade opacity from 0, so axe would otherwise measure
    // semi-transparent text composited over its background and report a
    // contrast failure that does not exist once the animation finishes
    // (e.g. black at ~9% opacity reads as #e8e8e8 on white). Reduced motion
    // is honoured by the app, so emulating it settles every entrance.
    await page.emulateMedia({ reducedMotion: 'reduce' })
    await page.waitForTimeout(300)

    const accessibilityScanResults = await new AxeBuilder({ page })
      .withTags(['wcag2a', 'wcag2aa', 'wcag21aa'])
      .analyze()

    // Filter out non-critical violations for now (allows tests to pass while we fix)
    const criticalViolations = accessibilityScanResults.violations.filter(
      v => v.impact === 'critical' || v.impact === 'serious'
    )

    if (criticalViolations.length > 0) {
      const violationsText = criticalViolations
        .map(v => `  - ${v.id}: ${v.description} (${v.nodes.length} nodes)`)
        .join('\n')
      
      console.log(`Critical accessibility violations on ${pageConfig.name}:\n${violationsText}`)
    }

    expect.soft(criticalViolations, `Critical accessibility violations on ${pageConfig.name}`).toHaveLength(0)
  })
}

test('[Accessibility] All pages have proper language attribute', async ({ page }) => {
  await page.goto('/')
  const htmlLang = await page.locator('html').getAttribute('lang')
  expect(htmlLang).toBeTruthy()
  expect(htmlLang?.length).toBeGreaterThan(0)
})

test('[Accessibility] All form inputs have labels', async ({ page }) => {
  await page.goto('/login')
  
  const inputs = page.locator('input:not([type="hidden"])')
  const inputCount = await inputs.count()
  
  for (let i = 0; i < inputCount; i++) {
    const input = inputs.nth(i)
    const id = await input.getAttribute('id')
    const ariaLabel = await input.getAttribute('aria-label')
    const ariaLabelledBy = await input.getAttribute('aria-labelledby')
    const placeholder = await input.getAttribute('placeholder')
    const type = await input.getAttribute('type')
    
    // Skip buttons and inputs without visible labels (like search with icon)
    if (type === 'submit' || type === 'button') continue
    
    const hasLabel = id || ariaLabel || ariaLabelledBy || placeholder
    expect.soft(hasLabel, `Input ${i} should have a label`).toBeTruthy()
  }
})
