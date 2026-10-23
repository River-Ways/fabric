import { useId, type SVGProps } from 'react'

interface AvenizeMarkProps extends SVGProps<SVGSVGElement> {
  size?: number
  variant?: 'brand' | 'inverse' | 'mono'
}

// Match public/brand/avenize-mark.svg: four rounded, connected lime panels
// from the selected Avenize identity. Never replace customer-uploaded logos.
const BRAND_PATHS = [
  "M2.8 43.5V40c0-3 1.2-5.4 3.3-7.5L30.4 8c2.5-2.6 4.8-3.6 6.8-3.2L45 13.1c2.6 2.7 3.5 5 3.5 8.4v10.2c0 5.2-4 8.8-9.1 8.8H9.2c-3 0-5.1.9-6.4 3Z",
  "M38.3 6.2c1.2-1.1 2.5-1.5 4.9-1.5h28.6c3.1 0 5 .9 7.4 3.3l12.5 12.9c2.4 2.4 3.2 4.9 3.2 8.4v25.8h-6.3c-3.2 0-5.7-1-8-3.3L37.2 8.6c-.8-.8-.5-1.5 1.1-2.4Z",
  "M7.7 43.6h12.4c4.1 0 6.4 1.1 9.1 3.8l7.3 7.5c2.8 2.9 3.6 5.2 3.6 9.3v29.4h-3.6c-4 0-6.2-.9-9-3.6L5.4 68.4c-2.2-2.1-3.1-4.3-3.1-7.6V49c0-3.4 2-5.4 5.4-5.4Z",
  "M52.8 41.5h10.5c4 0 6.2 1.2 9.1 4.1l20.3 20.5c2.4 2.5 3.3 4.8 3.3 7.9 0 4.8-3.3 7.3-8.1 7.5l-20.1.8c-4.2.2-6.9-1.1-9.9-4L46.2 65.9c-2.7-2.8-3.7-5.3-3.7-9v-5.4c0-6.1 4.1-10 10.3-10Z"
] as const

/** brand = Obsidian app tile; inverse = lime-only on dark; mono = currentColor. */
export function AvenizeMark({
  size = 24,
  variant = 'brand',
  className = '',
  ...props
}: AvenizeMarkProps) {
  const limeId = useId().replace(/:/g, '')
  const isMono = variant === 'mono'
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
      {variant === 'brand' && <rect width="64" height="64" rx="15" fill="var(--av-mark-obsidian, #0B0F0D)" />}
      {!isMono && (
        <defs>
          <linearGradient id={limeId} x1="12" y1="85" x2="89" y2="12" gradientUnits="userSpaceOnUse">
            <stop stopColor="#D8F45B" />
            <stop offset=".45" stopColor="#D9F319" />
            <stop offset="1" stopColor="#EEFF4B" />
          </linearGradient>
        </defs>
      )}
      <g transform="translate(9 9) scale(.46)">
        {BRAND_PATHS.map(d => <path key={d} d={d} fill={isMono ? 'currentColor' : `url(#${limeId})`} />)}
      </g>
    </svg>
  )
}
