import type { ReactNode } from 'react'

export type AvenizePerspectiveModule =
  | 'dashboard' | 'crm' | 'finance' | 'projects' | 'hr' | 'operations'
  | 'intelligence' | 'knowledge' | 'communication'

export type AvenizeExperienceDensity = 'explore' | 'work' | 'operate' | 'focus'

/**
 * Shared runtime contract for the perspective-driven UI layer.
 * The component carries semantics into the DOM so the visual system can keep
 * hierarchy, module recognition, density, motion and recovery consistent.
 */
export function AvenizePerspectiveSurface({
  module,
  density = 'work',
  children,
  className = '',
}: {
  module: AvenizePerspectiveModule
  density?: AvenizeExperienceDensity
  children: ReactNode
  className?: string
}) {
  return (
    <div
      data-avenize-surface="app"
      data-avenize-module={module}
      data-avenize-density={density}
      className={className}
    >
      {children}
    </div>
  )
}

export function AvenizeObject({
  children,
  state = 'populated',
  className = '',
}: {
  children: ReactNode
  state?: 'loading' | 'error' | 'empty' | 'first-use' | 'no-results' | 'populated' | 'success'
  className?: string
}) {
  return (
    <div data-avenize-object="card" data-avenize-state={state} className={className}>
      {children}
    </div>
  )
}
