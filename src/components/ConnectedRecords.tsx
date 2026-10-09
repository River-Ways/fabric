/**
 * ConnectedRecords — "what is this connected to?"
 *
 * The relationship graph has existed since 060/087 (`entity_relationships`,
 * `recursive_neighbors`) and is populated on every business event by
 * `handler_derive_relationships`. Nothing ever *showed* it: `fetchRelationships`
 * had zero callers, so a business that genuinely is one connected system still
 * looked like separate modules sharing a shell.
 *
 * This is the missing surface — one reusable panel any detail view drops in to
 * answer "what is this record related to?", reading data Avenize already
 * stores. It composes the existing graph and adds no table, engine or
 * dependency.
 *
 * It shows REAL names ("INV-1001 · created invoice", "Chidi Buyer · Acme Ltd"),
 * never a raw id: an id is not information for a business owner. Records whose
 * row has been deleted are omitted by the RPC rather than shown as dangling.
 *
 * Honest states: a record with no connections says so, and a graph migration
 * that is not deployed renders nothing at all, so no detail page can break
 * because of this panel.
 */

import { useEffect, useState } from 'react'
import { ArrowRight, Link2 } from 'lucide-react'
import { fetchConnectedRecords, type ConnectedRecord } from '../lib/businessOS'
import { businessObjectTypeFromSearchType, businessObjectLabel, businessObjectRoute } from '../lib/businessObject'

const TYPE_ACCENT: Record<string, string> = {
  person: 'var(--av-primary)',
  contact: 'var(--av-primary)',
  customer: 'var(--av-primary)',
  company: 'var(--av-primary)',
  organization: 'var(--av-primary)',
  employee: 'var(--av-primary)',
  staff: 'var(--av-primary)',
  deal: 'var(--av-success)',
  project: 'var(--av-accent)',
  task: 'var(--av-warning)',
  invoice: 'var(--av-success)',
  payment: 'var(--av-success)',
  meeting: 'var(--av-info)',
  document: 'var(--av-text-secondary)',
}

function accentFor(rawType: string): string {
  return TYPE_ACCENT[rawType] ?? 'var(--av-text-secondary)'
}

/** Turn a relationship label like `created_invoice` into `created invoice`. */
export function humanizeRelationship(raw: string | null): string | null {
  if (!raw) return null
  const words = raw.replace(/_/g, ' ').trim()
  return words.length ? words : null
}

/**
 * Group neighbours by entity type, shallowest first, deduped by id so a record
 * reachable by two paths is shown once.
 */
export function groupConnectedRecords(records: ConnectedRecord[]): Array<{ type: string; items: ConnectedRecord[] }> {
  const seen = new Set<string>()
  const byType = new Map<string, ConnectedRecord[]>()
  for (const r of [...records].sort((a, b) => (a.depth ?? 0) - (b.depth ?? 0))) {
    const key = `${r.entity_type}:${r.entity_id}`
    if (seen.has(key)) continue
    seen.add(key)
    const list = byType.get(r.entity_type) ?? []
    list.push(r)
    byType.set(r.entity_type, list)
  }
  return [...byType.entries()].map(([type, items]) => ({ type, items }))
}

export function ConnectedRecords({
  businessId,
  entityType,
  entityId,
  startType,
  title = 'Connected to this record',
  emptyHint,
  className,
}: {
  businessId?: string | null
  /** The graph entity type of the record being viewed. */
  entityType: string
  entityId?: string | null
  /** Some records are addressed by a different graph key than they display. */
  startType?: string
  title?: string
  emptyHint?: string
  className?: string
}) {
  const [records, setRecords] = useState<ConnectedRecord[] | null>(null)

  useEffect(() => {
    if (!businessId || !entityId) return
    let active = true
    fetchConnectedRecords(businessId, startType ?? entityType, entityId, 2)
      .then(rows => { if (active) setRecords(rows ?? []) })
      .catch(() => { if (active) setRecords(null) }) // migration absent -> render nothing
    return () => { active = false }
  }, [businessId, entityId, entityType, startType])

  // Not resolved yet, or the graph is not deployed: stay invisible rather than
  // flashing an empty state on every detail page.
  if (records === null) return null

  const groups = groupConnectedRecords(records)
  const total = groups.reduce((n, g) => n + g.items.length, 0)

  return (
    <section
      className={className}
      aria-label={title}
      style={{
        borderRadius: 'var(--av-radius-lg)',
        border: '1px solid var(--av-border)',
        background: 'var(--av-surface)',
        padding: 'var(--av-space-4)',
      }}
    >
      <header className="flex items-center gap-2 mb-3">
        <Link2 size={16} className="text-[var(--av-text-secondary)]" aria-hidden="true" />
        <h3 className="text-sm font-semibold text-[var(--av-text)]">{title}</h3>
        {total > 0 && (
          <span className="text-xs text-[var(--av-text-secondary)]">
            {total} connection{total === 1 ? '' : 's'}
          </span>
        )}
      </header>

      {groups.length === 0 ? (
        <p className="text-sm text-[var(--av-text-secondary)]">
          {emptyHint ?? 'Nothing is linked to this record yet. Connections appear as work moves through your business.'}
        </p>
      ) : (
        <div className="flex flex-col gap-3">
          {groups.map(group => {
            const mapped = businessObjectTypeFromSearchType(group.type)
            const label = mapped ? businessObjectLabel(mapped) : group.type.replace(/_/g, ' ')
            const accent = accentFor(group.type)
            return (
              <div key={group.type}>
                <p className="text-xs uppercase tracking-wide text-[var(--av-text-tertiary)] mb-1">
                  {label} · {group.items.length}
                </p>
                <ul className="flex flex-wrap gap-2">
                  {group.items.map(item => {
                    const route = mapped ? businessObjectRoute(mapped, item.entity_id) : null
                    const rel = humanizeRelationship(item.relationship)
                    const inner = (
                      <>
                        <span
                          aria-hidden="true"
                          style={{ width: 6, height: 6, borderRadius: '50%', background: accent, flex: 'none' }}
                        />
                        <span className="truncate" style={{ maxWidth: 200 }}>{item.title}</span>
                        {rel && (
                          <span className="text-[var(--av-text-secondary)]" style={{ fontSize: '0.75em' }}>
                            · {rel}
                          </span>
                        )}
                      </>
                    )
                    return (
                      <li key={item.entity_id}>
                        {route ? (
                          <a
                            href={route}
                            className="inline-flex items-center gap-1.5 text-sm rounded-full px-3 py-1"
                            style={{ background: 'var(--av-primary-soft)', color: 'var(--av-text)', border: `1px solid ${accent}` }}
                            title={item.subtitle ?? undefined}
                          >
                            {inner}
                            <ArrowRight size={12} aria-hidden="true" />
                          </a>
                        ) : (
                          <span
                            className="inline-flex items-center gap-1.5 text-sm rounded-full px-3 py-1 text-[var(--av-text-secondary)]"
                            style={{ background: 'var(--av-surface-2)', border: '1px solid var(--av-border)' }}
                            title={item.subtitle ?? undefined}
                          >
                            {inner}
                          </span>
                        )}
                      </li>
                    )
                  })}
                </ul>
              </div>
            )
          })}
        </div>
      )}
    </section>
  )
}
