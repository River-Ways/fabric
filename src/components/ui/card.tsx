import type { HTMLAttributes } from 'react'
import { cn } from '../../lib/utils'
import { AvenizeCard, AvenizeCardHeader, AvenizeCardContent, AvenizeCardFooter } from './avenize-primitives'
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

export function CardHeader({ className, ...props }: HTMLAttributes<HTMLDivElement>) {
  return <AvenizeCardHeader {...props} data-slot="card-header" className={cn('flex flex-col space-y-1.5', className)} />
}

export function CardTitle({ className, ...props }: HTMLAttributes<HTMLHeadingElement>) {
  return <h3 data-slot="card-title" className={cn('text-sm font-semibold leading-none tracking-tight text-[var(--av-text)]', className)} {...props} />
}

export function CardDescription({ className, ...props }: HTMLAttributes<HTMLParagraphElement>) {
  return <p data-slot="card-description" className={cn('text-xs leading-5 text-[var(--av-text-muted)]', className)} {...props} />
}

export function CardContent({ className, ...props }: HTMLAttributes<HTMLDivElement>) {
  return <AvenizeCardContent {...props} data-slot="card-content" className={cn('pt-0', className)} />
}

export function CardFooter({ className, ...props }: HTMLAttributes<HTMLDivElement>) {
  return <AvenizeCardFooter {...props} data-slot="card-footer" className={cn('pt-0', className)} />
}
