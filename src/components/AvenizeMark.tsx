import type { HTMLAttributes } from 'react'

interface AvenizeMarkProps extends HTMLAttributes<HTMLSpanElement> {
  /** Legacy sizing API retained for call-site compatibility. */
  size?: number
  variant?: 'brand' | 'mono'
}

/**
 * Canonical Avenize wordmark.
 * The historical component name is retained for compatibility. The active
 * identity is lowercase text only: no symbol, icon, monogram or geometric mark.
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
      className={('avenize-wordmark ' + className).trim()}
      style={{
        display: 'inline-block',
        color: variant === 'mono' ? 'currentColor' : 'var(--av-primary)',
        fontFamily: 'var(--av-font-display)',
        fontSize: Math.max(14, size * 0.58) + 'px',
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
