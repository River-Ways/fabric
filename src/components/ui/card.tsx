import { cn } from '../../lib/utils'
import { AvenizeCard } from './avenize-primitives'
import type { AvenizeCardProps } from './avenize-primitives'
import type { AvenizeCardKind } from './avenize-visual-cards'

export interface CardProps extends Omit<AvenizeCardProps, 'variant' | 'interactive'> {
  kind?: AvenizeCardKind
  interactive?: boolean
}

/** Compatibility adapter: AvenizeCard owns the single canonical card primitive. */
export function Card({ className, kind, interactive = false, ...props }: CardProps) {
  return (
    <AvenizeCard
      {...props}
      variant={interactive ? 'interactive' : 'elevated'}
      data-slot="card"
      data-card-role={kind ?? 'workspace'}
      data-avenize-object="card"
      data-avenize-card-kind={kind}
      className={cn(
        kind && 'av-visual-card',
        kind && 'av-visual-card--' + kind,
        interactive && 'av-visual-card--interactive',
        className,
      )}
    />
  )
}
