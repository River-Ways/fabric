import type { LucideIcon } from 'lucide-react'

export type AvenizeSegmentedItem = {
  id: string
  label: string
  icon?: LucideIcon
  count?: string | number
}

type AvenizeSegmentedControlProps = {
  items: readonly AvenizeSegmentedItem[]
  value: string
  onChange: (value: string) => void
  label: string
  className?: string
}

/**
 * Canonical compact choice group for switching a module's current view or
 * filter. It is a group of pressed buttons rather than an ARIA tab panel:
 * content remains owned by the consuming page.
 */
export function AvenizeSegmentedControl({
  items,
  value,
  onChange,
  label,
  className = '',
}: AvenizeSegmentedControlProps) {
  return (
    <div
      role="group"
      aria-label={label}
      data-avenize-pattern="segmented-control"
      className={['av-segmented-control', className].filter(Boolean).join(' ')}
    >
      {items.map((item) => {
        const Icon = item.icon
        const selected = value === item.id
        return (
          <button
            key={item.id}
            type="button"
            aria-pressed={selected}
            aria-label={item.count != null ? `${item.label} ${item.count}` : item.label}
            onClick={() => onChange(item.id)}
            className="av-segmented-control__item"
          >
            {Icon && <Icon size={15} aria-hidden="true" />}
            <span>{item.label}</span>
            {item.count != null && <span className="av-segmented-control__count">{item.count}</span>}
          </button>
        )
      })}
    </div>
  )
}

export default AvenizeSegmentedControl
