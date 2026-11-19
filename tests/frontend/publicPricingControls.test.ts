import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const root = process.cwd()
const html = readFileSync(resolve(root, 'public/pricing/index.html'), 'utf8')
const css = readFileSync(resolve(root, 'public/discovery.css'), 'utf8')
const script = readFileSync(resolve(root, 'public/pricing/pricing.js'), 'utf8')
const appPricing = readFileSync(resolve(root, 'src/pages/Pricing.tsx'), 'utf8')

describe('public pricing currency and billing controls', () => {
  it('provides accessible currency and billing selectors', () => {
    expect(html).toContain('data-currency="NGN" aria-pressed="true"')
    expect(html).toContain('data-currency="USD" aria-pressed="false"')
    expect(html).toContain('data-billing="monthly" aria-pressed="true"')
    expect(html).toContain('data-billing="yearly" aria-pressed="false"')
    expect(html).toContain('aria-label="Pricing preferences"')
  })

  it('uses the same published founding prices as the application pricing page', () => {
    for (const token of [
      'data-plan="starter" data-ngn-monthly="15000" data-ngn-yearly="150000" data-usd-monthly="19" data-usd-yearly="190"',
      'data-plan="team" data-ngn-monthly="48000" data-ngn-yearly="480000" data-usd-monthly="59" data-usd-yearly="590"',
      'data-plan="business" data-ngn-monthly="112000" data-ngn-yearly="1120000" data-usd-monthly="149" data-usd-yearly="1490"',
      'data-plan="pro" data-ngn-monthly="186000" data-ngn-yearly="1860000" data-usd-monthly="299" data-usd-yearly="2990"',
      'data-plan="scale" data-ngn-monthly="380000" data-ngn-yearly="3800000" data-usd-monthly="699" data-usd-yearly="6990"',
    ]) expect(html).toContain(token)
    expect(appPricing).toContain("yearly_cents: 15000000, usd_monthly_cents: 1900, usd_yearly_cents: 19000")
    expect(appPricing).toContain("yearly_cents: 48000000, usd_monthly_cents: 5900, usd_yearly_cents: 59000")
    expect(appPricing).toContain("useState(params.get('billing') === 'yearly')")
    expect(appPricing).toContain("setYearly(params.get('billing') === 'yearly')")
    expect(appPricing).toContain("nextParams.set('billing', next ? 'yearly' : 'monthly')")
    expect(appPricing).toContain("nextParams.set('currency', next)")
  })

  it('loads pricing interactions externally and calculates yearly monthly equivalents', () => {
    expect(html).toContain('<script src="/pricing/pricing.js" defer></script>')
    expect(script).toContain("Math.round(yearly / 12)")
    expect(script).toContain("' + 7.5% VAT'")
    expect(script).toContain('Paddle handles localized tax where applicable.')
    expect(script).toContain('https://app.avenize.com/pricing?currency=')
    expect(script).toContain("button.setAttribute('aria-pressed'")
  })

  it('styles controls with accessible touch targets and visible focus', () => {
    expect(css).toContain('min-height: 44px')
    expect(css).toContain('.pricing-choice[aria-pressed="true"]')
    expect(css).toContain('.pricing-choice:focus-visible')
  })
})
