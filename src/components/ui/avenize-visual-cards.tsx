import type { HTMLAttributes } from 'react'
import { cn } from '../../lib/utils'

export type AvenizeCardKind = 'signal' | 'action' | 'relationship' | 'workspace' | 'story'

export interface AvenizeVisualCardProps extends HTMLAttributes<HTMLDivElement> {
  kind?: AvenizeCardKind
  interactive?: boolean
}

export function AvenizeVisualCard({
  kind = 'workspace',
  interactive = false,
  className,
  ...props
}: AvenizeVisualCardProps) {
  return (
    <section
      {...props}
      className={cn(
        'av-visual-card',
        'av-visual-card--' + kind,
        interactive && 'av-visual-card--interactive',
        className,
      )}
      data-avenize-card-kind={kind}
      data-interactive={interactive || undefined}
    />
  )
}
