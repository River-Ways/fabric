import { type SVGProps } from 'react'

interface AvenizeMarkProps extends SVGProps<SVGSVGElement> {
  size?: number
  variant?: 'brand' | 'mono' | 'inverse'
}

/**
 * Canonical Avenize Connected-A concept.
 *
 * The connected geometric planes form a compact A-like structure: the
 * continuous silhouette expresses connection and direction; the lime bridge
 * is the point where separate parts become one working system.
 *
 * This is the first implementation of the approved creative direction.
 * Trademark clearance and final visual review remain separate approval gates.
 */
export function AvenizeMark({
  size = 24,
  variant = 'brand',
  className = '',
  ...props
}: AvenizeMarkProps) {
  const obsidian = 'var(--av-brand-obsidian, #111410)'
  const lime = 'var(--av-brand-lime, #D8F45B)'
  const ivory = 'var(--av-brand-porcelain, #F5F5F0)'
  const primary = variant === 'mono' ? 'currentColor' : variant === 'inverse' ? ivory : obsidian
  const accent = variant === 'mono' ? 'currentColor' : lime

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
      <path
        d="M8 53 25.2 12.7a7.3 7.3 0 0 1 13.5 0L56 53H44.1L32 24.1 19.8 53H8Z"
        fill={primary}
      />
      <path
        d="M20.1 35.2h23.8l4.7 10.4H15.4l4.7-10.4Z"
        fill={accent}
      />
      <path
        d="M27.7 17.4 32 7l4.3 10.4-4.3 10.2-4.3-10.2Z"
        fill={accent}
      />
    </svg>
  )
}
