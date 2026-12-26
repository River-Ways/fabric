import type { HTMLAttributes } from 'react'

interface AvenizeMarkProps extends HTMLAttributes<HTMLSpanElement> {
  size?: number
  variant?: 'brand' | 'mono'
}

/**
 * Canonical Avenize wordmark: lowercase text only, with no standalone icon.
 * Size preserves the former mark's sizing contract for existing surfaces.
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
      className={'avenize-brand-mark avenize-wordmark ' + className}
      role={props['aria-label'] ? 'img' : undefined}
      aria-hidden={props['aria-label'] ? undefined : true}
      style={{
        display: 'inline-flex',
        alignItems: 'center',
        flex: '0 0 auto',
        color: variant === 'mono' ? 'currentColor' : 'var(--av-primary)',
        fontFamily: 'var(--av-font-sans)',
        fontSize: Math.max(12, size * 0.52),
        fontWeight: 700,
        letterSpacing: '-0.075em',
        lineHeight: 1,
        textTransform: 'lowercase',
        whiteSpace: 'nowrap',
        ...style,
      }}
      {...props}
    >
      avenize
    </span>
  )
}
