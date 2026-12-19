import type { HTMLAttributes } from 'react'
import { AvenizeWordmark } from './AvenizeWordmark'

export interface AvenizeMarkProps extends HTMLAttributes<HTMLSpanElement> {
  /** Visual height in pixels. The wordmark width follows its natural proportions. */
  size?: number
  /** Kept for backwards compatibility; the wordmark is always single-colour. */
  variant?: 'brand' | 'mono'
}

/**
 * Compatibility name retained while existing surfaces migrate.
 *
 * avenize's approved identity is a lowercase connected wordmark only — never a
 * separate product symbol. The artwork itself lives in AvenizeWordmark; this
 * wrapper keeps the historical `avenize-wordmark` hook and the `size` API so
 * existing call sites keep working. Its colour is `--av-wordmark-color`.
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
        display: 'inline-flex',
        alignItems: 'center',
        color: 'var(--av-wordmark-color, var(--av-text))',
        lineHeight: 0,
        ...style,
      }}
    >
      {/* Optical sizing: the artwork's cap band is 100/188 of its box, so a
          slightly smaller box matches the previous text-lockup footprint. */}
      <AvenizeWordmark height={Math.max(10, size * 0.78)} label={props['aria-label'] ? 'avenize' : null} />
    </span>
  )
}

export default AvenizeMark
