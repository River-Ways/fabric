import type { HTMLAttributes } from 'react'
import { cn } from '../../lib/utils'
import type { AvenizeCardKind } from './avenize-visual-cards'

export interface CardProps extends HTMLAttributes<HTMLDivElement> {
  kind?: AvenizeCardKind
  interactive?: boolean
}

export function Card({ className, kind, interactive = false, ...props }: CardProps) {
  return (
    <div
      data-slot="card"
      data-variant={interactive ? 'interactive' : 'elevated'}
      data-card-role={kind ?? 'workspace'}
      data-avenize-object="card"
      data-avenize-card-kind={kind}
      data-interactive={interactive || undefined}
      className={cn(
        'av-card-base',
        kind && 'av-visual-card',
        kind && 'av-visual-card--' + kind,
        interactive && 'av-visual-card--interactive',
        className,
      )}
      {...props}
    />
  )
}

export function CardHeader({ className, ...props }: HTMLAttributes<HTMLDivElement>) {
  return <div data-slot="card-header" className={cn('av-card-header', 'flex flex-col space-y-1.5', className)} {...props} />
}

export function CardTitle({ className, ...props }: HTMLAttributes<HTMLHeadingElement>) {
  return <h3 data-slot="card-title" className={cn('text-sm font-semibold leading-none tracking-tight text-[var(--av-text)]', className)} {...props} />
}

export function CardDescription({ className, ...props }: HTMLAttributes<HTMLParagraphElement>) {
  return <p data-slot="card-description" className={cn('text-xs leading-5 text-[var(--av-text-muted)]', className)} {...props} />
}

export function CardContent({ className, ...props }: HTMLAttributes<HTMLDivElement>) {
  return <div data-slot="card-content" className={cn('av-card-content', 'pt-0', className)} {...props} />
}

export function CardFooter({ className, ...props }: HTMLAttributes<HTMLDivElement>) {
  return <div data-slot="card-footer" className={cn('av-card-footer', 'pt-0', className)} {...props} />
}
