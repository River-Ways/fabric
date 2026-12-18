import type { HTMLAttributes } from 'react'

export interface AvenizeMarkProps extends HTMLAttributes<HTMLSpanElement> {
  /** Visual height in pixels. The wordmark width follows its natural proportions. */
  size?: number
  /** Kept for backwards compatibility; the wordmark is always single-colour. */
  variant?: 'brand' | 'mono'
}

/**
 * Compatibility name retained while existing surfaces migrate.
 * Avenize's approved identity is a lowercase wordmark only — never a separate
 * product symbol. Colour is inherited from the surrounding semantic text token.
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
      data-avenize-wordmark="true"
      data-variant={variant}
      style={{
        fontSize: `${Math.max(12, size * 0.64)}px`,
        lineHeight: 0.92,
        ...style,
        color: 'var(--av-wordmark-color, var(--av-text))',
      }}
    >
      avenize
    </span>
  )
}
