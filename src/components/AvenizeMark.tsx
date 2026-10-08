import { useId, type SVGProps } from 'react'

interface AvenizeMarkProps extends SVGProps<SVGSVGElement> {
  size?: number
  variant?: 'brand' | 'mono'
}

/**
 * Canonical Avenize structural mark.
 *
 * Three interlocking planes express connected business structure and movement.
 * The middle plane carries Avenize's blue energy; the mark remains geometric,
 * legible and standalone at app-icon/favicons sizes.
 */
export function AvenizeMark({
  size = 24,
  variant = 'brand',
  className = '',
  ...props
}: AvenizeMarkProps) {
  const gradientId = useId().replace(/:/g, '')
  const primary = variant === 'mono' ? 'currentColor' : 'var(--av-mark-navy, #0B1F44)'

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
      {variant === 'brand' ? (
        <defs>
          <linearGradient id={gradientId} x1="7" y1="22" x2="57" y2="35" gradientUnits="userSpaceOnUse">
            <stop offset="0" stopColor="var(--av-mark-blue, #086CFF)" />
            <stop offset="1" stopColor="var(--av-mark-cyan, #0ED7FF)" />
          </linearGradient>
        </defs>
      ) : null}
      <path d="M7 18 32 4l25 14v7L32 11 7 25v-7Z" fill={primary} />
      <path
        d="M7 29 32 15l25 14v7L32 22 7 36v-7Z"
        fill={variant === 'brand' ? `url(#${gradientId})` : 'currentColor'}
      />
      <path d="M7 40 32 26l25 14v7L32 61 7 47v-7Z" fill={primary} />
    </svg>
  )
}
