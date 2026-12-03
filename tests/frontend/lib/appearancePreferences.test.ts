import { describe, expect, it } from 'vitest'
import { DEFAULT_USER_APPEARANCE, isDefaultUserAppearance, normalizeUserAppearance } from '../../../src/lib/appearancePreferences'

describe('personal appearance preferences', () => {
  it('defaults to the workspace appearance without overriding workspace choices', () => {
    expect(DEFAULT_USER_APPEARANCE).toEqual({
      theme: 'workspace',
      accentColor: null,
      borderRadius: 'workspace',
      density: 'comfortable',
      reducedMotion: false,
    })
  })

  it('recognizes the migration default so legacy local preferences can be restored', () => {
    expect(isDefaultUserAppearance(DEFAULT_USER_APPEARANCE)).toBe(true)
    expect(isDefaultUserAppearance({ ...DEFAULT_USER_APPEARANCE, theme: 'dark' })).toBe(false)
    expect(isDefaultUserAppearance({ ...DEFAULT_USER_APPEARANCE, accentColor: '#123456' })).toBe(false)
  })

  it('normalizes the database row into a validated user preference object', () => {
    expect(normalizeUserAppearance({
      appearance_theme_mode: 'dark',
      appearance_accent_color: '#345678',
      appearance_border_radius: 'xl',
      appearance_density: 'compact',
      reduced_motion: true,
    })).toEqual({
      theme: 'dark',
      accentColor: '#345678',
      borderRadius: 'xl',
      density: 'compact',
      reducedMotion: true,
    })
  })

  it('accepts legacy browser preference keys during migration', () => {
    expect(normalizeUserAppearance({
      theme: 'light',
      accentColor: '#123456',
      borderRadius: 'md',
      density: 'compact',
      reducedMotion: true,
    })).toEqual({
      theme: 'light',
      accentColor: '#123456',
      borderRadius: 'md',
      density: 'compact',
      reducedMotion: true,
    })
  })

  it('rejects malformed colours and unknown preference values', () => {
    expect(normalizeUserAppearance({
      appearance_theme_mode: 'solarized',
      appearance_accent_color: 'red',
      appearance_border_radius: 'giant',
      appearance_density: 'dense',
      reduced_motion: 'yes',
    })).toEqual(DEFAULT_USER_APPEARANCE)
  })
})
