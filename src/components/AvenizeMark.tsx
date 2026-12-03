import { type SVGProps } from 'react'

interface AvenizeMarkProps extends SVGProps<SVGSVGElement> {
  size?: number
  variant?: 'brand' | 'mono'
}

/**
 * Canonical Avenize structural mark.
 *
 * Three interlocking planes express connected business structure and movement.
 * The brand variant uses Obsidian and Electric Lime; the mono variant inherits
 * currentColor for contexts that require a single-colour mark.
 */
export function AvenizeMark({
  size = 24,
  variant = 'brand',
  className = '',
  ...props
}: AvenizeMarkProps) {
  const primary = variant === 'mono' ? 'currentColor' : 'var(--av-mark-obsidian)'
  const accent = variant === 'mono' ? 'currentColor' : 'var(--av-mark-lime)'

  return (
    <svg
      xmlns="http://www.w3.org/2000/svg"
      viewBox="0 0 64 64"
      width={size}
      height={size}
      fill="none"
      focusable="false"
      role={props['aria-label'] ? 'img' : undefined}
      aria-hidden={props['aria-label'] ? undefined : true}
      className={`avenize-brand-mark ${className}`.trim()}
      {...props}
    >
      {props['aria-label'] ? <title>{props['aria-label']}</title> : null}
      <path d="M7 18 32 4l25 14v7L32 11 7 25v-7Z" fill={primary} />
      <path d="M7 29 32 15l25 14v7L32 22 7 36v-7Z" fill={accent} />
      <path d="M7 40 32 26l25 14v7L32 61 7 47v-7Z" fill={primary} />
    </svg>
  )
}
