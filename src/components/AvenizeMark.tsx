import type { SVGProps } from 'react'

interface AvenizeMarkProps extends SVGProps<SVGSVGElement> {
  size?: number
  variant?: 'brand' | 'mono'
}

/**
 * Canonical Avenize four-part master mark.
 *
 * The supplied master artwork is consumed as an image so its four original
 * geometric pieces are never reconstructed, rearranged or distorted.
 * The Intersection Reverb is a separate preloader layer, not part of this mark.
 */
export function AvenizeMark({
  size = 24,
  variant = 'mono',
  className = '',
  ...props
}: AvenizeMarkProps) {
  const label = props['aria-label']

  return (
    <svg
      xmlns="http://www.w3.org/2000/svg"
      viewBox="0 0 64 64"
      width={size}
      height={size}
      fill="none"
      role={label ? 'img' : undefined}
      aria-hidden={label ? undefined : true}
      className={`avenize-brand-mark ${variant === 'mono' ? 'avenize-brand-mark--mono' : ''} ${className}`.trim()}
      {...props}
    >
      {label ? <title>{label}</title> : null}
      <image
        href="/brand/avenize-master-mark.png"
        x="0"
        y="0"
        width="64"
        height="64"
        preserveAspectRatio="xMidYMid meet"
        style={variant === 'mono' ? { filter: 'var(--av-mark-filter, brightness(0) saturate(100%))' } : undefined}
      />
    </svg>
  )
}
