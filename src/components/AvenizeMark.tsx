import type { HTMLAttributes } from 'react'

interface AvenizeMarkProps extends HTMLAttributes<HTMLSpanElement> {
  size?: number
  variant?: 'brand' | 'mono'
}

/**
 * Canonical Avenize wordmark.
 * Lowercase text only; no standalone symbol or decorative mark.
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
      data-avenize-wordmark="true"
      data-variant={variant}
      className={`avenize-wordmark ${className}`.trim()}
      style={{ fontSize: `${size * 0.55}px`, ...style }}
    >
      avenize
    </span>
  )
}
