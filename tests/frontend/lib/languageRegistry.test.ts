import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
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

  it('shows the full 40-language catalog while disabling untranslated options in Settings', () => {
    const settings = readFileSync(resolve(process.cwd(), 'src/pages/Settings.tsx'), 'utf8')
    expect(settings).toContain('GLOBAL_LANGUAGE_REGISTRY.map')
    expect(settings).toContain("disabled={language.rollout !== 'live'}")
    expect(settings).toContain('GLOBAL_LANGUAGE_REGISTRY.length')
    expect(settings).toContain('LANGUAGES.length')
    expect(settings).toContain('settings-language-availability')
  })

  it('resolves regional locales to language catalogs', () => {
    expect(resolveLanguageForLocale('en-NG')).toBe('en')
    expect(resolveLanguageForLocale('pt-BR')).toBe('pt')
    expect(resolveLanguageForLocale('es-MX')).toBe('es')
    expect(resolveLanguageForLocale('ar-AE')).toBe('ar')
    expect(REGIONAL_LOCALES.length).toBeGreaterThan(10)
  })
})
