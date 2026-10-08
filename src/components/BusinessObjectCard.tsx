/**
 * BusinessObjectCard — renders a real Avenize record inside an AI answer.
 *
 * Sarah must be able to answer "what's happening with Acme?" with the account
 * itself, not a paragraph about it. This is the reusable primitive for that:
 * any surface that resolves a record into a BusinessObject can render it here.
 *
 * Tokens only (no module-specific colors); the type accent comes from the
 * existing Avenize relationship/accent token family so a card reads correctly
 * in both themes.
 */

import { ArrowRight, Building2, CalendarDays, CheckSquare, CreditCard, FileText,
  Landmark, Package, Receipt, TrendingUp, User, UserRound, Users } from 'lucide-react'
import type { ComponentType } from 'react'
import { businessObjectLabel, type BusinessObject, type BusinessObjectType } from '../lib/businessObject'
import { Avatar } from './ImageComponents'

const ICONS: Record<BusinessObjectType, ComponentType<{ size?: number; className?: string }>> = {
  person: UserRound,
  company: Building2,
  contact: Users,
  deal: TrendingUp,
  project: CheckSquare,
  task: CheckSquare,
  invoice: Receipt,
  expense: CreditCard,
  meeting: CalendarDays,
  document: FileText,
  product: Package,
  employee: User,
  payment: Landmark,
}

export function BusinessObjectCard({
  object,
  onOpen,
  onAction,
}: {
  object: BusinessObject
  onOpen?: (object: BusinessObject) => void
  onAction?: (object: BusinessObject, action: NonNullable<BusinessObject['actions']>[number]) => void
}) {
  const Icon = ICONS[object.type]
  const open = () => (onOpen ? onOpen(object) : undefined)

  return (
    <div className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] overflow-hidden">
      <div className="flex items-start gap-3 p-3">
        <span
          className="mt-0.5 shrink-0 rounded-lg flex items-center justify-center"
          style={{ width: 32, height: 32, background: 'var(--av-primary-soft)', color: 'var(--av-primary)' }}
          aria-hidden="true"
        >
          <Icon size={16} />
        </span>

        <div className="min-w-0 flex-1">
          <div className="flex items-center gap-2 flex-wrap">
            <p className="text-sm font-semibold text-[var(--av-text)] truncate">{object.title}</p>
            <span className="text-[10px] uppercase tracking-wide text-[var(--av-text-muted)]">
              {businessObjectLabel(object.type)}
            </span>
          </div>
          {object.subtitle ? (
            <p className="text-xs text-[var(--av-text-muted)] mt-0.5">{object.subtitle}</p>
          ) : null}

          {object.fields?.length ? (
            <dl className="mt-2 grid grid-cols-2 gap-x-4 gap-y-1.5">
              {object.fields.map((field) => (
                <div key={field.label} className="min-w-0">
                  <dt className="text-[10px] uppercase tracking-wide text-[var(--av-text-muted)] truncate">{field.label}</dt>
                  <dd className="text-xs font-medium text-[var(--av-text)] truncate">{field.value}</dd>
                </div>
              ))}
            </dl>
          ) : null}

          {object.owner ? (
            <div className="flex items-center gap-1.5 mt-2">
              <Avatar name={object.owner.name} size={18} />
              <span className="text-[11px] text-[var(--av-text-muted)]">
                Owner: <span className="text-[var(--av-text)]">{object.owner.name}</span>
              </span>
            </div>
          ) : null}

          {object.source ? (
            <p className="text-[10px] text-[var(--av-text-muted)] mt-1.5">Source: {object.source.label}</p>
          ) : null}
        </div>
      </div>

      <div className="flex flex-wrap items-center gap-1.5 border-t border-[var(--av-border)] px-3 py-2">
        <button
          type="button"
          onClick={open}
          className="text-[11px] px-2.5 py-1.5 rounded-full border border-[var(--av-border)] text-[var(--av-text)] hover:border-[var(--av-primary)] hover:text-[var(--av-primary)] inline-flex items-center gap-1 transition"
        >
          Open {businessObjectLabel(object.type).toLowerCase()} <ArrowRight size={10} />
        </button>
        {object.actions?.map((action) => (
          <button
            key={action.label}
            type="button"
            onClick={() => onAction?.(object, action)}
            className="text-[11px] px-2.5 py-1.5 rounded-full border border-[var(--av-border)] text-[var(--av-text)] hover:border-[var(--av-primary)] hover:text-[var(--av-primary)] transition"
          >
            {action.label}
          </button>
        ))}
      </div>
    </div>
  )
}

export default BusinessObjectCard
