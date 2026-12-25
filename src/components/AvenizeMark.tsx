import type { HTMLAttributes, CSSProperties } from 'react'

interface AvenizeMarkProps extends HTMLAttributes<HTMLSpanElement> {
  size?: number
  variant?: 'brand' | 'mono'
}

/**
 * Canonical Avenize wordmark.
 * Brand Constitution v4 requires a lowercase, text-only wordmark: no symbol,
 * monogram, badge, gradient or standalone icon.
 */
export function AvenizeMark({ size = 24, variant: _variant, className = '', style, 'aria-label': ariaLabel, ...spanProps }: AvenizeMarkProps) {
  const wordmarkStyle: CSSProperties = {
    fontSize: `${Math.max(12, Math.round(size * 0.58))}px`,
    lineHeight: 1,
    fontFamily: 'Fraunces, Newsreader, Georgia, serif',
    fontWeight: 700,
    letterSpacing: '-0.055em',
    ...style,
  }
  return (
    <span
      className={`avenize-wordmark ${className}`.trim()}
      style={wordmarkStyle}
      aria-label={ariaLabel ?? 'Avenize'}
      {...spanProps}
    >
      avenize
    </span>
  )
}
