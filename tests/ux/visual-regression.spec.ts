import { test, expect } from '@playwright/test'

/**
 * Visual regression tests.
 *
 * Uses Playwright's canonical `toHaveScreenshot` pixel comparison. The previous
 * hand-rolled byte comparison returned 0 whenever the two PNG byte lengths
 * differed -- i.e. essentially always -- so its assertion could never pass and
 * the visual check was effectively dead (a false-green, the exact class the
 * constitution forbids). Baselines are refreshed deliberately with:
 *
 *   npx playwright test tests/ux/visual-regression.spec.ts --update-snapshots
 */

const PAGES_TO_SNAPSHOT = [
  { name: 'Login', path: '/login' },
  { name: 'Signup', path: '/signup' },
  // Auth-gated routes are intentionally absent: without a session they render a
  // login redirect, so a baseline of them would assert nothing real.
]

test.describe('Visual Regression', () => {
  for (const pageConfig of PAGES_TO_SNAPSHOT) {
    test(`[Visual] ${pageConfig.name} matches baseline`, async ({ page }) => {
      await page.goto(pageConfig.path)
      await page.waitForLoadState('networkidle')

      // Settle entrance animation before sampling pixels.
      await page.waitForTimeout(500)

      await expect(page).toHaveScreenshot(`${pageConfig.name.toLowerCase()}.png`, {
        maxDiffPixelRatio: 0.02,
        animations: 'disabled',
      })
    })
  }
})

test.describe('Layout Tests', () => {
  test('[Layout] No overlapping elements on dashboard', async ({ page }) => {
    await page.goto('/app/dashboard')
    await page.waitForLoadState('networkidle')
    
    // Check for overlapping elements using JavaScript
    const overlaps = await page.evaluate(() => {
      const elements = Array.from(document.querySelectorAll('*'))
      const rects: { el: Element; rect: DOMRect }[] = []
      
      for (const el of elements) {
        if (el.children.length === 0 || el.tagName === 'BUTTON' || el.tagName === 'A') {
          const rect = el.getBoundingClientRect()
          if (rect.width > 0 && rect.height > 0) {
            rects.push({ el, rect })
          }
        }
      }
      
      const overlaps: { text1: string; text2: string }[] = []
      
      for (let i = 0; i < Math.min(rects.length, 100); i++) {
        for (let j = i + 1; j < Math.min(rects.length, 100); j++) {
          const a = rects[i].rect
          const b = rects[j].rect
          
          // Check for significant overlap
          const overlapX = Math.max(0, Math.min(a.x + a.width, b.x + b.width) - Math.max(a.x, b.x))
          const overlapY = Math.max(0, Math.min(a.y + a.height, b.y + b.height) - Math.max(a.y, b.y))
          
          if (overlapX > a.width * 0.5 && overlapY > a.height * 0.5) {
            overlaps.push({
              text1: rects[i].el.textContent?.substring(0, 30) || rects[i].el.tagName,
              text2: rects[j].el.textContent?.substring(0, 30) || rects[j].el.tagName,
            })
          }
        }
      }
      
      return overlaps
    })
    
    if (overlaps.length > 0) {
      console.log('Overlapping elements found:', overlaps)
    }
    
    expect(overlaps, 'No significant element overlaps').toHaveLength(0)
  })

  test('[Layout] Text is not cut off', async ({ page }) => {
    await page.goto('/app/dashboard')
    await page.waitForLoadState('networkidle')
    
    // Check for truncated text that shouldn't be
    const issues = await page.evaluate(() => {
      const issues: string[] = []
      
      const elements = document.querySelectorAll('p, span, div, h1, h2, h3, h4, h5, h6')
      
      for (const el of elements) {
        const style = window.getComputedStyle(el)
        const rect = el.getBoundingClientRect()
        
        // Check if text is being cut off
        if (el.scrollWidth > rect.width && el.scrollHeight > rect.height) {
          // Text overflow is happening
          if (style.overflow !== 'hidden' && style.textOverflow !== 'ellipsis') {
            issues.push(`${el.tagName}: "${el.textContent?.substring(0, 30)}" is cut off`)
          }
        }
      }
      
      return issues.slice(0, 10) // Limit to first 10 issues
    })
    
    if (issues.length > 0) {
      console.log('Text overflow issues:', issues)
    }
    
    // This is a soft check - some overflow is intentional
    expect.soft(issues.length, 'Minimal text overflow issues').toBeLessThan(5)
  })
})

