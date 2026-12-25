import type { HTMLAttributes } from 'react'

interface AvenizeMarkProps extends HTMLAttributes<HTMLSpanElement> {
  /** Retained for call-site compatibility; controls wordmark scale. */
  size?: number
  variant?: 'brand' | 'mono'
}

/**
 * Canonical Avenize identity: lowercase text-only wordmark.
 * No icon, monogram, symbol, gradient or legacy mark is rendered.
 */
export function AvenizeMark({
  size = 24,
  variant = 'brand',
  className = '',
  style,
  ...props
}: AvenizeMarkProps) {
  return (
    <span
      {...props}
      className={`avenize-wordmark ${className}`.trim()}
      style={{
        display: 'inline-block',
        color: variant === 'mono' ? 'currentColor' : 'var(--av-primary, #12372A)',
        fontFamily: 'var(--av-font-display, "Fraunces Variable", Georgia, serif)',
        fontSize: `${Math.max(14, size * 0.58)}px`,
        fontWeight: 700,
        letterSpacing: '-0.045em',
        lineHeight: 1,
        textTransform: 'lowercase',
        whiteSpace: 'nowrap',
        ...style,
      }}
    >
      avenize
    </span>
  )
}
