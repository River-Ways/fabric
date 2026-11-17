import type { ReactNode } from 'react'

type AvenizePageHeaderProps = {
  title: ReactNode
  description?: ReactNode
  children?: ReactNode
  className?: string
}

/**
 * The shared page-heading contract used by Avenize business modules.
 * Keeps the page identity and primary actions predictable without owning
 * routing, permissions, or business workflow state.
 */
export function AvenizePageHeader({ title, description, children, className = '' }: AvenizePageHeaderProps) {
  return (
    <header
      className={['av-page-header', className].filter(Boolean).join(' ')}
      data-avenize-pattern="page-header"
    >
      <div className="av-page-header__copy">
        <h1 className="av-page-title">{title}</h1>
        {description != null && <p className="av-page-description">{description}</p>}
      </div>
      {children != null && <div className="av-page-header__actions">{children}</div>}
    </header>
  )
}

export default AvenizePageHeader
