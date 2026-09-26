import { describe, expect, it } from 'vitest'
import {
  GLOBAL_LANGUAGE_REGISTRY,
  GLOBAL_LANGUAGE_TARGET,
  LIVE_LANGUAGE_CODES,
  PLANNED_LANGUAGE_CODES,
  REGIONAL_LOCALES,
  resolveLanguageForLocale,
} from '../../../src/lib/languageRegistry'

describe('global language registry', () => {
  it('contains exactly the intended global target', () => {
    expect(GLOBAL_LANGUAGE_REGISTRY).toHaveLength(GLOBAL_LANGUAGE_TARGET)
    expect(new Set(GLOBAL_LANGUAGE_REGISTRY.map((item) => item.code)).size).toBe(GLOBAL_LANGUAGE_TARGET)
  })

  it('keeps rollout sets complete and disjoint', () => {
    expect(new Set([...LIVE_LANGUAGE_CODES, ...PLANNED_LANGUAGE_CODES]).size).toBe(GLOBAL_LANGUAGE_TARGET)
    expect(LIVE_LANGUAGE_CODES).toContain('en')
    expect(LIVE_LANGUAGE_CODES).toContain('yo')
    expect(LIVE_LANGUAGE_CODES).toContain('ha')
    expect(LIVE_LANGUAGE_CODES).toContain('ig')
  })

  it('defines direction for every language', () => {
    expect(GLOBAL_LANGUAGE_REGISTRY.every((item) => item.dir === 'ltr' || item.dir === 'rtl')).toBe(true)
    expect(GLOBAL_LANGUAGE_REGISTRY.filter((item) => item.dir === 'rtl').map((item) => item.code))
      .toEqual(expect.arrayContaining(['ar', 'ur', 'fa', 'he']))
  })

  it('resolves regional locales to language catalogs', () => {
    expect(resolveLanguageForLocale('en-NG')).toBe('en')
    expect(resolveLanguageForLocale('pt-BR')).toBe('pt')
    expect(resolveLanguageForLocale('es-MX')).toBe('es')
    expect(resolveLanguageForLocale('ar-AE')).toBe('ar')
    expect(REGIONAL_LOCALES.length).toBeGreaterThan(10)
  })
})
