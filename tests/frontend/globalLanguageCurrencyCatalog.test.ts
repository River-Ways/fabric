import { describe, expect, it } from 'vitest'
import {
  GLOBAL_LANGUAGE_REGISTRY,
  LIVE_LANGUAGE_CODES,
  PLANNED_LANGUAGE_CODES,
} from '../../src/lib/languageRegistry'
import { CURRENCY_CATALOG } from '../../src/lib/currencyCatalog'

describe('Avenize global language and currency catalogs', () => {
  it('lists the complete 40-language target with live and planned rollout separated', () => {
    expect(GLOBAL_LANGUAGE_REGISTRY).toHaveLength(40)
    expect(LIVE_LANGUAGE_CODES).toHaveLength(10)
    expect(PLANNED_LANGUAGE_CODES).toHaveLength(30)
    expect(new Set(GLOBAL_LANGUAGE_REGISTRY.map((item) => item.code)).size).toBe(40)
    expect(LIVE_LANGUAGE_CODES).toContain('en')
    expect(LIVE_LANGUAGE_CODES).toContain('yo')
    expect(PLANNED_LANGUAGE_CODES).toContain('pcm')
  })

  it('offers a broad ISO currency catalog independently of user country', () => {
    expect(CURRENCY_CATALOG.length).toBeGreaterThanOrEqual(40)
    expect(new Set(CURRENCY_CATALOG.map((item) => item.code)).size).toBe(CURRENCY_CATALOG.length)
    expect(CURRENCY_CATALOG.map((item) => item.code)).toContain('NGN')
    expect(CURRENCY_CATALOG.map((item) => item.code)).toContain('USD')
    expect(CURRENCY_CATALOG.map((item) => item.code)).toContain('GBP')
    expect(CURRENCY_CATALOG.map((item) => item.code)).toContain('EUR')
  })
})
