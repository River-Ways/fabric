import type { HTMLAttributes } from 'react'
import { cn } from '@/lib/utils'
import { AvenizeIcon, type AvenizeIconName } from './avenize-icon'

export type AvenizeRelationshipStage = {
  id: string
  label: string
  icon: AvenizeIconName
  state?: 'current' | 'complete' | 'pending' | 'blocked'
}

export interface AvenizeRelationshipFlowProps extends HTMLAttributes<HTMLOListElement> {
  stages: AvenizeRelationshipStage[]
  activeId?: string
}

export function AvenizeRelationshipFlow({ stages, activeId, className, ...props }: AvenizeRelationshipFlowProps) {
  return (
    <ol
      {...props}
      className={cn('av-relationship-flow', className)}
      aria-label={props['aria-label'] ?? 'Business relationship'}
    >
      {stages.map((stage, index) => {
        const active = activeId ? stage.id === activeId : stage.state === 'current'
        const complete = stage.state === 'complete'
        const blocked = stage.state === 'blocked'
        return (
          <li
            key={stage.id}
            className={cn(
              'av-relationship-flow__stage',
              active && 'av-relationship-flow__stage--current',
              complete && 'av-relationship-flow__stage--complete',
              blocked && 'av-relationship-flow__stage--blocked',
            )}
            data-state={active ? 'current' : stage.state ?? 'pending'}
          >
            <span className="av-relationship-flow__node" aria-hidden="true">
              <AvenizeIcon name={stage.icon} size="sm" />
            </span>
            <span className="av-relationship-flow__label">{stage.label}</span>
            {index < stages.length - 1 && <span className="av-relationship-flow__connector" aria-hidden="true" />}
          </li>
        )
      })}
    </ol>
  )
}
