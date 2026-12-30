import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { describe, expect, it } from 'vitest'

const pricing = readFileSync(resolve(process.cwd(), 'src/pages/Pricing.tsx'), 'utf8')

describe('pricing page content structure', () => {
  it('keeps six distinct decision-support sections on the pricing page', () => {
    const markers = [...pricing.matchAll(/data-content-section="([^"]+)"/g)].map((match) => match[1])
    expect(markers).toEqual([
      'pricing-intro',
      'pricing-plans',
      'pricing-fit-guide',
      'pricing-transparency',
      'pricing-payment',
      'pricing-faq',
    ])
    expect(new Set(markers).size).toBe(6)
  })

  it('gives every content section an accessible heading relationship', () => {
    const sections = [...pricing.matchAll(/<section\b([^>]*)>/g)].map((match) => match[1])
    const marked = sections.filter((attributes) => attributes.includes('data-content-section='))
    expect(marked).toHaveLength(6)
    for (const attributes of marked) {
      expect(attributes).toMatch(/aria-labelledby="[^"]+"/)
    }
  })

  it('explains payment verification without treating a browser return as proof', () => {
    expect(pricing).toContain('provider confirmation must be verified by the server')
    expect(pricing).toContain('Nigerian NGN checkout uses Paystack')
    expect(pricing).toContain('International USD checkout uses Paddle')
  })
})
