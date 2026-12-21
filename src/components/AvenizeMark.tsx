import { useId, type SVGProps } from 'react'

interface AvenizeMarkProps extends SVGProps<SVGSVGElement> {
  size?: number
  variant?: 'brand' | 'mono'
}

/**
 * Canonical Avenize wordmark.
 * Lowercase connected typography is the identity; there is no separate A-icon.
 */
export function AvenizeMark({
  size = 24,
  variant = 'brand',
  className = '',
  ...props
}: AvenizeMarkProps) {
  const gradientId = useId().replace(/:/g, '')
  const width = size * 4.0625

  return (
    <svg
      xmlns="http://www.w3.org/2000/svg"
      viewBox="0 0 260 64"
      width={width}
      height={size}
      fill="none"
      role={props['aria-label'] ? 'img' : undefined}
      aria-hidden={props['aria-label'] ? undefined : true}
      className={`avenize-wordmark ${className}`.trim()}
      {...props}
    >
      {props['aria-label'] ? <title>{props['aria-label']}</title> : null}
      {variant === 'brand' ? (
        <defs>
          <linearGradient id={gradientId} x1="0" y1="0" x2="260" y2="0" gradientUnits="userSpaceOnUse">
            <stop offset="0" stopColor="var(--av-color-deep-emerald, #087A50)" />
            <stop offset="1" stopColor="var(--av-color-electric-emerald, #19D889)" />
          </linearGradient>
        </defs>
      ) : null}
      <text
        x="6"
        y="49"
        fill={variant === 'brand' ? `url(#${gradientId})` : 'currentColor'}
        fontFamily="var(--av-font-sans), Arial, sans-serif"
        fontSize="52"
        fontWeight="700"
        letterSpacing="-2.1"
      >avenize</text>
    </svg>
  )
}
