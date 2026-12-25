import { type SVGProps } from 'react'

interface AvenizeMarkProps extends SVGProps<SVGSVGElement> {
  size?: number
  variant?: 'brand' | 'mono'
}

/**
 * Text-only lowercase avenize wordmark.
 * The former geometric symbol and gradient mark are retired.
 */
export function AvenizeMark({
  size = 24,
  variant = 'brand',
  className = '',
  ...props
}: AvenizeMarkProps) {
  const fill = variant === 'mono' ? 'currentColor' : 'var(--av-brand-forest, #12372A)'
  return (
    <svg
      xmlns="http://www.w3.org/2000/svg"
      viewBox="0 0 220 48"
      width={size * 4.6}
      height={size}
      fill="none"
      role={props['aria-label'] ? 'img' : undefined}
      aria-hidden={props['aria-label'] ? undefined : true}
      className={`avenize-brand-mark avenize-wordmark ${className}`.trim()}
      {...props}
    >
      {props['aria-label'] ? <title>{props['aria-label']}</title> : null}
      <text
        x="2"
        y="38"
        fill={fill}
        fontFamily="Fraunces, Newsreader, Georgia, serif"
        fontSize="40"
        fontWeight="600"
        letterSpacing="-1.8"
      >avenize</text>
    </svg>
  )
}
