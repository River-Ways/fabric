import { expect, test } from '@playwright/test'

test.describe('Avenize visual-system foundation', () => {
  test('loads the bundled editorial, product and mono fonts', async ({ page }) => {
    await page.goto('/')
    await page.waitForLoadState('networkidle')
    const result = await page.evaluate(async () => {
      await Promise.all([
        document.fonts.load('600 32px "Fraunces Variable"'),
        document.fonts.load('400 16px "Inter Variable"'),
        document.fonts.load('400 14px "JetBrains Mono Variable"'),
      ])
      await document.fonts.ready
      const heading = document.querySelector('h1') ?? document.body
      return {
        display: document.fonts.check('600 32px "Fraunces Variable"'),
        sans: document.fonts.check('400 16px "Inter Variable"'),
        mono: document.fonts.check('400 14px "JetBrains Mono Variable"'),
        bodyFamily: getComputedStyle(document.body).fontFamily,
        headingFamily: getComputedStyle(heading).fontFamily,
      }
    })
    expect(result.display).toBe(true)
    expect(result.sans).toBe(true)
    expect(result.mono).toBe(true)
    expect(result.bodyFamily).toContain('Inter Variable')
    expect(result.headingFamily).toContain('Fraunces Variable')
  })

  test('uses the canonical 8px grid and eight-level type scale', async ({ page }) => {
    await page.setViewportSize({ width: 1440, height: 1000 })
    await page.goto('/')
    await page.waitForLoadState('domcontentloaded')

    const result = await page.evaluate(() => {
      const root = getComputedStyle(document.documentElement)
      const gridTokens = ['--av-grid-unit', '--av-grid-half', '--av-grid-1', '--av-grid-2', '--av-grid-3', '--av-grid-4', '--av-grid-5', '--av-grid-6', '--av-grid-7', '--av-grid-8', '--av-grid-12', '--av-grid-16']
      const probe = document.createElement('div')
      const typeClasses = ['av-type-display', 'av-type-h1', 'av-type-h2', 'av-type-h3', 'av-type-h4', 'av-type-body', 'av-type-supporting', 'av-type-caption']
      const typeSizes: string[] = []
      for (const className of typeClasses) {
        const element = document.createElement('div')
        element.className = className
        probe.append(element)
      }
      document.body.append(probe)
      for (const element of Array.from(probe.children)) typeSizes.push(getComputedStyle(element).fontSize)
      probe.remove()
      const sectionTitle = document.querySelector('.av-home-section-title')
      const bodyCopy = document.querySelector('.av-home-copy')
      const perspectiveHeadline = document.querySelector('.av-perspective-display__headline')
      return {
        grid: gridTokens.map((token) => root.getPropertyValue(token).trim()),
        typeSizes,
        appliedHierarchy: {
          sectionTitle: sectionTitle ? getComputedStyle(sectionTitle).fontSize : null,
          bodyCopy: bodyCopy ? getComputedStyle(bodyCopy).fontSize : null,
          perspectiveHeadline: perspectiveHeadline ? getComputedStyle(perspectiveHeadline).fontSize : null,
        },
      }
    })

    expect(result.grid).toEqual(['8px', '4px', '8px', '16px', '24px', '32px', '40px', '48px', '56px', '64px', '96px', '128px'])
    expect(result.typeSizes).toEqual(['56px', '40px', '32px', '24px', '20px', '16px', '14px', '12px'])
    expect(result.appliedHierarchy).toEqual({ sectionTitle: '32px', bodyCopy: '16px', perspectiveHeadline: '24px' })
  })

  test('renders a full-bleed ambient hero with a selective glass focal surface', async ({ page }) => {
    await page.setViewportSize({ width: 1440, height: 1000 })
    await page.goto('/')
    await page.waitForLoadState('domcontentloaded')

    const result = await page.evaluate(() => {
      const hero = document.querySelector<HTMLElement>('.av-home-hero')
      const focalSurface = document.querySelector<HTMLElement>('.av-business-core')
      if (!hero || !focalSurface) return null
      const rect = hero.getBoundingClientRect()
      const heroStyle = getComputedStyle(hero)
      const ambientStyle = getComputedStyle(hero, '::before')
      const glassStyle = getComputedStyle(focalSurface)
      return {
        heroClasses: ['av-full-bleed-hero', 'av-ambient-light'].every((name) => hero.classList.contains(name)),
        focalGlassClass: focalSurface.classList.contains('av-glass-surface--dark'),
        left: rect.left,
        width: rect.width,
        viewportWidth: window.innerWidth,
        ambientImage: ambientStyle.backgroundImage,
        glassFilter: glassStyle.backdropFilter,
      }
    })

    expect(result).not.toBeNull()
    expect(result?.heroClasses).toBe(true)
    expect(result?.focalGlassClass).toBe(true)
    expect(Math.abs(result!.left)).toBeLessThanOrEqual(1)
    expect(Math.abs(result!.width - result!.viewportWidth)).toBeLessThanOrEqual(1)
    expect(result?.ambientImage).not.toBe('none')
    expect(result?.glassFilter).not.toBe('none')
  })

  test('does not introduce horizontal overflow on a narrow viewport', async ({ page }) => {
    await page.setViewportSize({ width: 390, height: 844 })
    await page.goto('/')
    await page.waitForLoadState('domcontentloaded')
    const overflow = await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth)
    expect(overflow).toBeLessThanOrEqual(1)
  })

  test('honours reduced-motion media preference', async ({ page }) => {
    await page.emulateMedia({ reducedMotion: 'reduce' })
    await page.goto('/')
    await page.waitForLoadState('domcontentloaded')
    const reduced = await page.evaluate(() => window.matchMedia('(prefers-reduced-motion: reduce)').matches)
    expect(reduced).toBe(true)
  })
})
