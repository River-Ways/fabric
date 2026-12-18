import type { SVGProps } from 'react'

export type AvenizeMotifVariant = 'owner' | 'invite' | 'return' | 'progress'

interface AvenizeMotifProps extends SVGProps<SVGSVGElement> {
  variant?: AvenizeMotifVariant
}

/** Supporting brand motif: continuous pathways that connect people and progress. */
export function AvenizeMotif({
  variant = 'progress',
  className = '',
  ...props
}: AvenizeMotifProps) {
  const paths: Record<AvenizeMotifVariant, string[]> = {
    owner: [
      'M18 94 C74 94 84 94 118 94 C154 94 164 52 206 52 C244 52 250 24 282 24',
      'M118 94 C154 94 164 136 206 136 C244 136 250 164 282 164',
      'M206 52 C224 52 232 94 252 94 L282 94',
    ],
    invite: [
      'M18 28 C74 28 86 28 120 28 C158 28 168 94 208 94',
      'M18 160 C74 160 86 160 120 160 C158 160 168 94 208 94',
      'M208 94 C238 94 248 94 282 94',
    ],
    return: [
      'M18 94 C18 34 74 12 132 28 C182 42 194 88 164 116 C138 140 96 128 96 94 C96 68 126 54 148 70 C168 84 164 112 146 122 C184 144 230 138 282 94',
    ],
    progress: [
      'M18 128 C58 128 68 94 104 94 C140 94 146 54 184 54 C220 54 232 94 282 24',
      'M104 94 C142 94 146 134 184 134 C220 134 238 112 282 94',
    ],
  }

  return (
    <svg
      {...props}
      viewBox="0 0 300 188"
      fill="none"
      aria-hidden="true"
      focusable="false"
      className={`av-motif ${className}`.trim()}
      data-avenize-motif={variant}
    >
      <g className="av-motif__tracks">
        {paths[variant].map((path, index) => (
          <g key={index}>
            <path className="av-motif__line" d={path} />
            <path className="av-motif__trace" d={path} pathLength="1" />
          </g>
        ))}
      </g>
      <g className="av-motif__nodes">
        {variant === 'invite' ? (
          <>
            <circle cx="18" cy="28" r="4" />
            <circle cx="18" cy="160" r="4" />
            <circle cx="208" cy="94" r="5" />
            <circle cx="282" cy="94" r="4" />
          </>
        ) : variant === 'return' ? (
          <>
            <circle cx="18" cy="94" r="4" />
            <circle cx="146" cy="122" r="4" />
            <circle cx="282" cy="94" r="4" />
          </>
        ) : (
          <>
            <circle cx="18" cy={variant === 'owner' ? 94 : 128} r="4" />
            <circle cx="184" cy="94" r="5" />
            <circle cx="282" cy="94" r="4" />
          </>
        )}
      </g>
    </svg>
  )
}
