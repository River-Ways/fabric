import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const read = (path: string) => readFileSync(resolve(process.cwd(), path), 'utf8')
const foundation = read('src/styles/avenize-constitution.css')
const structural = read('src/styles/avenize-design-constitution.css')

describe('Avenize design-token constitution', () => {
  it('defines one canonical 4px spacing, radius and motion scale', () => {
    for (const token of [
      '--av-space-1: 4px', '--av-space-2: 8px', '--av-space-3: 12px',
      '--av-space-4: 16px', '--av-space-5: 24px', '--av-space-6: 32px',
      '--av-space-7: 48px', '--av-space-8: 64px', '--av-space-9: 96px',
      '--av-space-10: 128px',
      '--av-radius-control: 8px', '--av-radius-card: 12px',
      '--av-radius-panel: 16px', '--av-radius-architectural: 24px',
      '--av-motion-feedback: 100ms', '--av-motion-interaction: 200ms',
      '--av-motion-structural: 280ms', '--av-motion-emphasis: 360ms',
    ]) expect(foundation, token).toContain(token)
  })

  it('does not let the structural layer redefine foundation-owned tokens', () => {
    const owned = /--av-(?:space-(?:[1-9]|10)|radius-(?:control|card|panel|architectural)|motion-(?:feedback|interaction|structural|emphasis)|ease-(?:standard|enter|exit))\s*:/g
    expect([...new Set(structural.match(owned) ?? [])]).toEqual([])
  })

  it('keeps 44px targets on shared action and form controls', () => {
    const button = read('src/components/ui/button.tsx')
    const input = read('src/components/ui/input.tsx')
    const select = read('src/components/ui/select.tsx')
    const checkbox = read('src/components/ui/checkbox.tsx')
    const toggle = read('src/components/ui/switch.tsx')
    expect(button).toContain('min-h-11')
    expect(button).toContain('min-w-11')
    expect(input).toContain('min-h-11')
    expect(select).toContain('min-h-11')
    expect(checkbox).toContain('h-11 w-11')
    expect(toggle).toContain('h-11 w-11')
  })

  it('uses approved semantic action and alert colours', () => {
    const button = read('src/components/ui/button.tsx')
    const alert = read('src/components/ui/alert.tsx')
    expect(button).toContain('bg-[var(--av-primary)] text-[var(--av-color-parchment)]')
    expect(button).toContain('bg-[var(--av-danger)] text-[var(--av-color-obsidian)]')
    expect(alert).toContain('var(--av-danger-soft)')
    expect(alert).not.toMatch(/bg-red-50|border-red-200|text-red-900/)
  })

  it('routes Sheet through the canonical overlay engine', () => {
    const sheet = read('src/components/ui/sheet.tsx')
    const overlay = read('src/components/ui/avenize-primitives.tsx')
    const styles = read('src/styles/avenize-design-constitution.css')
    const registry = JSON.parse(read('scripts/ui_constitution_registry.json')) as {
      canonical: { modal: { adapters?: string[] } }
    }
    expect(sheet).toContain("import { AvenizeOverlay } from './avenize-primitives'")
    expect(sheet).toContain('<AvenizeOverlay')
    expect(sheet).not.toContain("document.addEventListener('keydown'")
    expect(sheet).not.toContain("document.body.style.overflow")
    expect(overlay).toContain("'top'")
    expect(styles).toContain(".av-overlay-panel[data-side='top']")
    expect(registry.canonical.modal.adapters).toContain('src/components/ui/sheet.tsx')
  })

  it('routes the shared Skeleton API through the canonical loading family', () => {
    const adapter = read('src/components/ui/skeleton.tsx')
    const canonical = read('src/components/Skeleton.tsx')
    const registry = JSON.parse(read('scripts/ui_constitution_registry.json')) as {
      canonical: { skeleton: { owner: string; adapters?: string[] } }
    }
    expect(adapter).toContain("import { Skeleton as CanonicalSkeleton } from '../Skeleton'")
    expect(adapter).toContain('<CanonicalSkeleton')
    expect(canonical).toContain('export interface SkeletonProps')
    expect(registry.canonical.skeleton.owner).toBe('src/components/Skeleton.tsx')
    expect(registry.canonical.skeleton.adapters).toContain('src/components/ui/skeleton.tsx')
  })

  it('routes the shared Card API through the canonical AvenizeCard primitive', () => {
    const card = read('src/components/ui/card.tsx')
    const registry = JSON.parse(read('scripts/ui_constitution_registry.json')) as {
      canonical: { card: { owner: string; adapters?: string[] } }
    }
    expect(card).toContain("import { AvenizeCard, AvenizeCardHeader, AvenizeCardContent, AvenizeCardFooter } from './avenize-primitives'")
    expect(card).toContain('<AvenizeCard')
    expect(card).toContain('export function CardHeader')
    expect(card).toContain('export function CardTitle')
    expect(card).toContain('export function CardDescription')
    expect(card).toContain('<AvenizeCardHeader')
    expect(card).toContain('<AvenizeCardContent')
    expect(card).toContain('<AvenizeCardFooter')
    expect(registry.canonical.card.owner).toBe('src/components/ui/avenize-primitives.tsx')
    expect(registry.canonical.card.adapters).toContain('src/components/ui/card.tsx')
  })

  it('routes Popover through the canonical overlay engine', () => {
    const popover = read('src/components/ui/popover.tsx')
    const overlay = read('src/components/ui/avenize-primitives.tsx')
    const styles = read('src/styles/avenize-design-constitution.css')
    const registry = JSON.parse(read('scripts/ui_constitution_registry.json')) as {
      canonical: { modal: { adapters?: string[] } }
    }
    expect(popover).toContain("import { AvenizeOverlay } from './avenize-primitives'")
    expect(popover).toContain('<AvenizeOverlay')
    expect(popover).toContain('closeOnOutside')
    expect(popover).not.toContain("document.addEventListener('keydown'")
    expect(popover).not.toContain("document.addEventListener('pointerdown'")
    expect(overlay).toContain("closeOnOutside = false")
    expect(styles).toContain("[data-anchor-align='start']")
    expect(styles).toContain("[data-anchor-align='center']")
    expect(registry.canonical.modal.adapters).toContain('src/components/ui/popover.tsx')
  })

  it('keeps dialog semantics on one labelled overlay root', () => {
    const overlay = read('src/components/ui/avenize-primitives.tsx')
    const dialog = read('src/components/ui/dialog.tsx')
    expect(overlay).toContain('aria-labelledby={ariaLabelledBy}')
    expect(overlay).toContain('aria-describedby={ariaDescribedBy}')
    expect(dialog).toContain("ariaLabelledBy={ariaLabelledBy ?? 'avenize-dialog-title'}")
    expect(dialog).not.toContain('role="dialog"')
  })

  it('preserves reduced-motion behaviour in the canonical token layer', () => {
    expect(foundation).toContain('@media (prefers-reduced-motion: reduce)')
    expect(foundation).toContain('animation-duration: 0.01ms !important')
    expect(foundation).toContain('transition-duration: 0.01ms !important')
  })
  it('keeps JavaScript motion on the canonical duration and easing tokens', () => {
    const motion = read('src/components/PremiumMotion.tsx')
    expect(foundation).toContain('--av-motion-scroll: 1050ms')
    expect(foundation).toContain('--av-motion-loading: 1200ms')
    expect(foundation).toContain('--av-motion-spinner: 640ms')
    expect(foundation).toContain('--av-ease-linear: linear')
    const styles = [read('src/styles/avenize-design-constitution.css'), read('src/styles/avenize-visual-system.css'), foundation]
    const declarations = styles.flatMap((css) =>
      [...css.matchAll(/(?:transition(?:-[\w-]+)?|animation(?:-[\w-]+)?)\s*:\s*([^;}]+)/g)]
        .map((match) => match[1].trim())
    )
    const literalDurations = declarations.flatMap((declaration) =>
      [...declaration.matchAll(/(?:\d*\.?\d+)(?:ms|s)\b/g)]
        .map((match) => match[0])
        .filter((duration) => !['0ms', '1ms', '.01ms', '0.01ms'].includes(duration))
    )
    expect(literalDurations).toEqual([])
    expect(motion).toContain("motionSeconds('--av-motion-scroll', 1.05)")
    expect(motion).toContain("motionSeconds('--av-motion-structural', 0.28)")
    expect(motion).toContain("motionSeconds('--av-motion-emphasis', 0.36)")
    expect(motion).toContain("motionSeconds('--av-motion-interaction', 0.2)")
    expect(motion).toContain("getPropertyValue('--av-ease-standard')")
    expect(motion).toContain("preference.addEventListener('change', applyMotionPreference)")
    expect(motion).toContain("preference.addEventListener('change', start)")
    expect(motion).not.toMatch(/duration:\s*0\.\d+/)
  })

})