import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

vi.mock('../../../src/lib/supabase', () => ({ supabase: {} }))
vi.mock('../../../src/lib/AuthContext', () => ({ useAuth: () => ({ staff: null }) }))

import { applyBrandingThemeVariables, DEFAULT_BRANDING } from '../../../src/lib/BrandingContext'

describe('Avenize/customer branding boundary', () => {
  const root = document.documentElement

  beforeEach(() => {
    root.style.cssText = ''
    root.className = ''
    delete root.dataset.avenizeSurface
    delete root.dataset.brandTheme
  })

  afterEach(() => {
    root.style.cssText = ''
    root.className = ''
    delete root.dataset.avenizeSurface
    delete root.dataset.brandTheme
  })

  it('keeps public pages on Avenize tokens even when customer defaults are blue', () => {
    root.dataset.avenizeSurface = 'public'
    root.style.setProperty('--av-primary', '#12372A')
    root.style.setProperty('--av-surface', '#F5F1E6')
    root.style.setProperty('--av-text', '#101614')

    applyBrandingThemeVariables({
      ...DEFAULT_BRANDING,
      primary_color: 'rgb(6, 74, 143)',
      surface_color: '#FFFFFF',
      text_color: '#111827',
      theme_mode: 'dark',
    })

    expect(root.style.getPropertyValue('--av-primary')).toBe('#12372A')
    expect(root.style.getPropertyValue('--av-surface')).toBe('#F5F1E6')
    expect(root.style.getPropertyValue('--av-text')).toBe('#101614')
    expect(root.style.getPropertyValue('--av-customer-accent')).toBe('')
    expect(root.classList.contains('dark')).toBe(false)
    expect(root.dataset.brandTheme).toBeUndefined()
  })

  it('allows only a customer accent on the authenticated app surface', () => {
    root.dataset.avenizeSurface = 'app'
    root.style.setProperty('--av-primary', '#12372A')
    root.style.setProperty('--av-surface', '#F5F1E6')
    root.style.setProperty('--av-text', '#101614')

    applyBrandingThemeVariables({
      ...DEFAULT_BRANDING,
      primary_color: 'rgb(6, 74, 143)',
      surface_color: '#FFFFFF',
      text_color: '#111827',
      accent_color: '#D9A21B',
      theme_mode: 'light',
    })

    expect(root.style.getPropertyValue('--av-primary')).toBe('#12372A')
    expect(root.style.getPropertyValue('--av-surface')).toBe('#F5F1E6')
    expect(root.style.getPropertyValue('--av-text')).toBe('#101614')
    expect(root.style.getPropertyValue('--av-customer-accent')).toBe('#D9A21B')
    expect(root.style.getPropertyValue('--av-customer-accent-soft')).toContain('color-mix')
    expect(root.style.getPropertyValue('--av-font-family')).toBe('')
  })

  it('uses Avenize defaults for a new workspace branding record', () => {
    expect(DEFAULT_BRANDING.primary_color).toBe('#12372A')
    expect(DEFAULT_BRANDING.accent_color).toBe('#0F7A55')
    expect(DEFAULT_BRANDING.background_color).toBe('#F5F1E6')
    expect(DEFAULT_BRANDING.surface_color).toBe('#F5F1E6')
    expect(DEFAULT_BRANDING.text_color).toBe('#101614')
  })
})
