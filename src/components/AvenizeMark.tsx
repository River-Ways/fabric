import { type SVGProps } from 'react'

interface AvenizeMarkProps extends SVGProps<SVGSVGElement> {
  size?: number
  variant?: 'brand' | 'mono' | 'inverse'
}

/**
 * Avenize layered mark: three offset geometric planes joined by a lime bridge.
 * The compact silhouette preserves the selected stacked-layers direction
 * rather than forcing the mark into a literal letterform.
 */
export function AvenizeMark({
  size = 24,
  variant = 'brand',
  className = '',
  ...props
}: AvenizeMarkProps) {
  const lime = 'var(--av-brand-lime, #D8F45B)'
  const ivory = 'var(--av-brand-porcelain, #F5F5F0)'
  const primary = variant === 'mono' ? 'currentColor' : variant === 'inverse' ? ivory : 'var(--av-brand-obsidian, #111410)'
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
      <path d="M9 20 31.8 8 55 20 32 32 9 20Z" fill={primary} />
      <path d="M9 29 17 24.8 32 32.6 47 24.8 55 29 32 41 9 29Z" fill={accent} />
      <path d="M9 38 17 33.8 32 41.6 47 33.8 55 38 32 50 9 38Z" fill={primary} />
      <path d="M17 47 32 55 47 47 39 42.8 32 46.4 25 42.8 17 47Z" fill={primary} />
    </svg>
  )
}
