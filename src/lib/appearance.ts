// Shared appearance layer.
//
// Two different things are deliberately kept apart:
//   * WORKSPACE BRANDING (BrandingSettings) belongs to the business and changes
//     the logo, brand name and brand colours every member sees.
//   * USER APPEARANCE (this module) belongs to one person and changes only how
//     that person's workspace is rendered. It can never alter another member's
//     view or the workspace brand.
//
// The default is the canonical neutral Obsidian identity. Electric Lime is an
// opt-in accent, not the product default: the brand constitution keeps the core
// identity neutral, and a user who wants a stronger accent can choose it.

import { useCallback, useEffect, useState } from 'react'

export type AccentChoice = 'obsidian' | 'lime'
export type DensityChoice = 'comfortable' | 'compact'

export interface Appearance {
  accent: AccentChoice
  density: DensityChoice
}

export const DEFAULT_APPEARANCE: Appearance = {
  accent: 'obsidian',
  density: 'comfortable',
}

const STORAGE_PREFIX = 'avenize.appearance.v1'

function storageKey(userId?: string | null): string {
  return userId ? `${STORAGE_PREFIX}:${userId}` : STORAGE_PREFIX
}

function coerce(raw: unknown): Appearance {
  if (!raw || typeof raw !== 'object') return { ...DEFAULT_APPEARANCE }
  const value = raw as Partial<Appearance>
  return {
    accent: value.accent === 'lime' ? 'lime' : 'obsidian',
    density: value.density === 'compact' ? 'compact' : 'comfortable',
  }
}

export function readAppearance(userId?: string | null): Appearance {
  try {
    const raw = window.localStorage.getItem(storageKey(userId))
    return raw ? coerce(JSON.parse(raw)) : { ...DEFAULT_APPEARANCE }
  } catch {
    return { ...DEFAULT_APPEARANCE }
  }
}

export function writeAppearance(userId: string | null | undefined, appearance: Appearance): void {
  try {
    window.localStorage.setItem(storageKey(userId), JSON.stringify(appearance))
  } catch {
    // A private-mode or quota failure must never break the workspace.
  }
}

export function applyAppearance(appearance: Appearance): void {
  if (typeof document === 'undefined') return
  const root = document.documentElement
  root.setAttribute('data-av-accent', appearance.accent)
  root.setAttribute('data-av-density', appearance.density)
}

export function useAppearance(userId?: string | null) {
  const [appearance, setAppearance] = useState<Appearance>(() => readAppearance(userId))

  useEffect(() => {
    setAppearance(readAppearance(userId))
  }, [userId])

  useEffect(() => {
    applyAppearance(appearance)
  }, [appearance])

  const update = useCallback((next: Partial<Appearance>) => {
    setAppearance((current) => {
      const merged = coerce({ ...current, ...next })
      writeAppearance(userId, merged)
      return merged
    })
  }, [userId])

  const reset = useCallback(() => {
    const next = { ...DEFAULT_APPEARANCE }
    writeAppearance(userId, next)
    setAppearance(next)
  }, [userId])

  return {
    appearance,
    setAccent: (accent: AccentChoice) => update({ accent }),
    setDensity: (density: DensityChoice) => update({ density }),
    reset,
  }
}
