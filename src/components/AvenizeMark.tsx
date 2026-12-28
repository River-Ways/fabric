import type { SVGProps } from 'react'

interface AvenizeMarkProps extends SVGProps<SVGSVGElement> {
  size?: number
  variant?: 'brand' | 'dark' | 'light'
}

/**
 * Canonical Avenize app mark.
 * The standalone wave-shaped lowercase "a" is for app icons, favicons and
 * secondary monogram placements. The primary marketing lockup remains the
 * lowercase text-only "avenize" wordmark.
 */
export function AvenizeMark({
  size = 24,
  variant = 'brand',
  className = '',
  ...props
}: AvenizeMarkProps) {
  const asset = variant === 'light' ? '/brand/avenize-mark-light.svg' : '/brand/avenize-mark-dark.svg'

  return (
    <svg
      xmlns="http://www.w3.org/2000/svg"
      viewBox="0 0 1024 1024"
      width={size}
      height={size}
      role={props['aria-label'] ? 'img' : undefined}
      aria-hidden={props['aria-label'] ? undefined : true}
      className={`avenize-brand-mark ${className}`.trim()}
      {...props}
    >
      {props['aria-label'] ? <title>{props['aria-label']}</title> : null}
      <image href={asset} width="1024" height="1024" preserveAspectRatio="xMidYMid meet" />
    </svg>
  )
}
