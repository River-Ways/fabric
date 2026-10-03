import type { SVGProps } from 'react'

interface AvenizeMarkProps extends SVGProps<SVGSVGElement> {
  size?: number
  variant?: 'brand' | 'mono'
}

/**
 * Canonical Avenize Business Architecture mark.
 *
 * Three structural planes express the business foundation, value flow and
 * connected operating structure. The negative space creates an abstract A.
 */
export function AvenizeMark({
  size = 24,
  variant = 'brand',
  className = '',
  ...props
}: AvenizeMarkProps) {
  const primary = variant === 'mono' ? 'currentColor' : 'var(--av-brand-navy, #0B1F44)'
  const accent = variant === 'mono' ? 'currentColor' : 'var(--av-brand-gold, #D4AF37)'

  return (
    <svg
      xmlns="http://www.w3.org/2000/svg"
      viewBox="0 0 64 64"
      width={size}
      height={size}
      fill="none"
      role={props['aria-label'] ? 'img' : undefined}
      aria-hidden={props['aria-label'] ? undefined : true}
      className={`avenize-brand-mark ${className}`.trim()}
      {...props}
    >
      {props['aria-label'] ? <title>{props['aria-label']}</title> : null}
      <path d="M7 22.5 32 7l25 15.5-8 5L32 17 15 27.5 7 22.5Z" fill={primary} />
      <path d="M7 35 32 19.5 57 35l-8 5L32 29.5 15 40 7 35Z" fill={accent} />
      <path d="M15 40 23 45v9.2L32 59l9-4.8V45l8-5v9L32 61 15 49v-9Z" fill={primary} />
      <path d="m27.5 35.5 4.5-2.8 4.5 2.8-4.5 2.8-4.5-2.8Z" fill="white" opacity=".96" />
    </svg>
  )
}
