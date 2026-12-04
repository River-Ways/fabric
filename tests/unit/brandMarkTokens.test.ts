import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

describe('Avenize brand mark tokens', () => {
  it('maps mark colors to the canonical product identity tokens', () => {
    const brand = readFileSync(new URL('../../src/styles/avenize-brand.css', import.meta.url), 'utf8')

    expect(brand).toContain('--av-mark-obsidian: var(--av-product-obsidian)')
    expect(brand).toContain('--av-mark-lime: var(--av-product-lime)')
  })
})
