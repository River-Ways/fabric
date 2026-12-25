import type { SVGProps } from 'react'

interface AvenizeMarkProps extends SVGProps<SVGSVGElement> {
  size?: number
  variant?: 'dark' | 'light'
}

/** Canonical Avenize mark. The uploaded brand artwork is the single source of truth. */
export function AvenizeMark({ size = 24, variant = 'dark', className = '', ...props }: AvenizeMarkProps) {
  return (
    <svg
      xmlns="http://www.w3.org/2000/svg"
      viewBox="0 0 1024 1024"
      width={size}
      height={size}
      role={props['aria-label'] ? 'img' : undefined}
      aria-hidden={props['aria-label'] ? undefined : true}
      className={`avenize-brand-mark ${className}`.trim()}
      data-variant={variant}
      {...props}
    >
      {props['aria-label'] ? <title>{props['aria-label']}</title> : null}
      <image href={variant === 'light' ? '/brand/avenize-mark-light.jpg' : '/brand/avenize-mark-dark.jpg'} width="1024" height="1024" preserveAspectRatio="xMidYMid meet" />
    </svg>
  )
}
