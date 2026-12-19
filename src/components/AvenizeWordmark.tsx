import type { SVGProps } from 'react'

/**
 * The avenize wordmark — Direction C, "Fully Connected / Progressive Motion".
 *
 * Real vector artwork, not a typographic lockup: one continuous monoline path
 * plus the dot of the "i", so every letter is physically joined to the next.
 * There is deliberately no separate A-symbol; the wordmark IS the logo.
 *
 * Source of truth for the geometry: scripts/generate_wordmark.py.
 * Colour is inherited (currentColor) so a single artwork serves obsidian-on-paper,
 * lime-on-obsidian and any approved single-colour application.
 */
export const WORDMARK_VIEWBOX = '-18 -42 534 188'
export const WORDMARK_ASPECT = 534 / 188

const WORDMARK_PATH =
  'M 6 74 A 34 36 0 1 1 74 74 A 34 36 0 1 1 6 74 M 74 38 L 74 110 M 73 110 C 80 114 90 114 98 110 ' +
  'M 125 110 L 98 20 L 125 110 L 152 20 M 152 20 C 156 32 160 48 166 57 M 176 57 L 234 57 ' +
  'A 34 45 0 1 0 221.85 91.47 M 234 92 C 242 84 248 58 252 48 M 252 110 L 252 48 A 29 29 0 0 1 310 48 ' +
  'L 310 110 M 310 110 C 317 104 323 58 330 20 M 330 20 L 330 110 M 337 110 C 343 114 352 114 360 110 ' +
  'M 360 20 L 416 20 L 364 110 L 420 110 M 420 110 C 424 102 428 76 432 57 M 442 57 L 500 57 ' +
  'A 34 45 0 1 0 487.85 91.47 C 472 108 486 106 498 96'

export interface AvenizeWordmarkProps extends Omit<SVGProps<SVGSVGElement>, 'height' | 'width'> {
  /** Rendered height in pixels. Width follows the artwork's natural proportions. */
  height?: number
  /** Accessible name. Pass `null` when the wordmark is decorative and the
   *  surrounding link already carries the brand name. */
  label?: string | null
}

export function AvenizeWordmark({ height = 28, label = 'avenize', className, style, ...props }: AvenizeWordmarkProps) {
  return (
    <svg
      {...props}
      className={className}
      style={{ height, width: 'auto', display: 'block', ...style }}
      viewBox={WORDMARK_VIEWBOX}
      role={label ? 'img' : undefined}
      aria-label={label ?? undefined}
      aria-hidden={label ? undefined : true}
      focusable="false"
      data-avenize-wordmark="true"
      data-avenize-wordmark-artwork="connected"
    >
      {label ? <title>{label}</title> : null}
      <g
        transform="skewX(-2.5)"
        fill="none"
        stroke="currentColor"
        strokeWidth={13}
        strokeLinecap="round"
        strokeLinejoin="round"
      >
        <path d={WORDMARK_PATH} />
        <circle cx={331} cy={-7} r={7.6} fill="currentColor" stroke="none" />
      </g>
    </svg>
  )
}

export default AvenizeWordmark
