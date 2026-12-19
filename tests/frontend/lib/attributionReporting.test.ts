import { describe, expect, it } from 'vitest'
import { ATTRIBUTION_CARD_TITLE, ATTRIBUTION_COVERAGE_NOTE } from '../../../src/lib/discoveryIntel'

// The coverage limits are a reporting contract, not copy: the card must name the
// provider it counts and must state what it cannot see. Without these the number
// reads as total campaign revenue, which it is not.
describe('attribution reporting contract', () => {
  it('names the payment provider it counts', () => {
    expect(ATTRIBUTION_CARD_TITLE).toContain('Paystack')
    expect(ATTRIBUTION_CARD_TITLE.toLowerCase()).not.toContain('total revenue')
  })

  it('states that attribution is browser-bound', () => {
    expect(ATTRIBUTION_COVERAGE_NOTE).toMatch(/cross-device/i)
    expect(ATTRIBUTION_COVERAGE_NOTE).toMatch(/offline/i)
  })

  it('states that the figure is not total revenue', () => {
    expect(ATTRIBUTION_COVERAGE_NOTE).toMatch(/not total business revenue/i)
  })

  it('is discoverable in the product, not only in documentation', async () => {
    const source = await import('node:fs').then((fs) =>
      fs.readFileSync('src/pages/DiscoveryIntelligence.tsx', 'utf8'),
    )
    expect(source).toContain('ATTRIBUTION_CARD_TITLE')
    expect(source).toContain('ATTRIBUTION_COVERAGE_NOTE')
  })
})
