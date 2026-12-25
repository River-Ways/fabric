import { useId, type SVGProps } from 'react'

interface AvenizeMarkProps extends SVGProps<SVGSVGElement> {
  /** Wordmark height in pixels. Width scales with the lowercase wordmark. */
  size?: number
  variant?: 'brand' | 'mono'
}

/** Canonical lowercase, text-only Avenize wordmark. */
export function AvenizeMark({
  size = 24,
  variant = 'brand',
  className = '',
  ...props
}: AvenizeMarkProps) {
  const titleId = useId()
  const color = variant === 'mono' ? 'currentColor' : 'var(--av-primary)'
  return (
    <svg
      xmlns="http://www.w3.org/2000/svg"
      viewBox="0 0 184 44"
      width={size * (184 / 44)}
      height={size}
      fill="none"
      role={props['aria-label'] ? 'img' : undefined}
      aria-hidden={props['aria-label'] ? undefined : true}
      className={`avenize-wordmark ${className}`.trim()}
      {...props}
    >
      {props['aria-label'] ? <title id={titleId}>{props['aria-label']}</title> : null}
      <text
        x="2"
        y="35"
        fill={color}
        fontFamily='"Plus Jakarta Sans Variable", "Plus Jakarta Sans", Inter, ui-sans-serif, system-ui, sans-serif'
        fontSize="36"
        fontWeight="700"
        letterSpacing="-1.8"
      >avenize</text>
    </svg>
  )
}
