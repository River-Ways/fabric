import { useMemo, useState } from 'react'
import { AlertTriangle, Clock, Inbox, Plus, RefreshCw, Search, UserRound } from 'lucide-react'
import EmptyState from '../EmptyState'
import {
  caseMatchesQuery,
  groupCasesByStatus,
  slaTone,
  SLA_STATE_LABEL,
  type SupportBoard,
  type SupportCase,
  type SlaState,
  type Tone,
} from '../../lib/support'

interface Props {
  board: SupportBoard | null
  loading: boolean
  error: string | null
  role: string | null
  selectedId?: string | null
  onRetry: () => void
  onSelect: (id: string) => void
  onMove: (id: string, status: string) => void
  onNew: () => void
}

const TONE_CLASS: Record<Tone, string> = {
  success: 'bg-[var(--av-success-soft)] text-[var(--av-success)]',
  warning: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]',
  danger: 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]',
  primary: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]',
  muted: 'bg-[var(--av-surface-3)] text-[var(--av-text-muted)]',
}

const PRIORITY_DOT: Record<string, string> = {
  urgent: 'bg-[var(--av-danger)]',
  high: 'bg-[var(--av-warning)]',
  medium: 'bg-[var(--av-primary)]',
  low: 'bg-[var(--av-text-muted)]',
}

function SlaChip({ state }: { state: SlaState }) {
  return (
    <span className={`inline-flex items-center gap-1 rounded-full px-2 py-0.5 text-[11px] font-medium ${TONE_CLASS[slaTone(state)]}`}>
      {state === 'breached' || state === 'at_risk' ? <AlertTriangle size={11} aria-hidden="true" /> : <Clock size={11} aria-hidden="true" />}
      {SLA_STATE_LABEL[state]}
    </span>
  )
}

export default function CaseBoard({
  board, loading, error, role, selectedId, onRetry, onSelect, onMove, onNew,
}: Props) {
  const [query, setQuery] = useState('')
  const [priority, setPriority] = useState('all')
  const [sla, setSla] = useState('all')
  const [assignee, setAssignee] = useState('all')
  const [dragOver, setDragOver] = useState<string | null>(null)

  const cases = board?.cases ?? []
  const statuses = board?.statuses ?? []

  const assignees = useMemo(() => {
    const map = new Map<string, string>()
    for (const item of cases) {
      if (item.assignee_id) map.set(item.assignee_id, item.assignee_name ?? 'Team member')
    }
    return Array.from(map.entries()).sort((a, b) => a[1].localeCompare(b[1]))
  }, [cases])

  const filtered = useMemo(() => cases.filter((item) => {
    if (!caseMatchesQuery(item, query)) return false
    if (priority !== 'all' && item.priority !== priority) return false
    if (sla !== 'all' && item.sla_state !== sla) return false
    if (assignee === 'unassigned' && item.assignee_id) return false
    if (assignee !== 'all' && assignee !== 'unassigned' && item.assignee_id !== assignee) return false
    return true
  }), [cases, query, priority, sla, assignee])

  if (loading && !board) {
    return (
      <div className="space-y-4" aria-busy="true" aria-label="Loading support cases">
        <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
          {[1, 2, 3, 4].map((i) => <div key={i} className="h-24 animate-pulse rounded-2xl bg-[var(--av-surface-3)]" />)}
        </div>
        <div className="grid gap-3 md:grid-cols-3">
          {[1, 2, 3].map((i) => <div key={i} className="h-64 animate-pulse rounded-2xl bg-[var(--av-surface-3)]" />)}
        </div>
      </div>
    )
  }

  if (error && !board) {
    return (
      <div role="alert" className="rounded-2xl border border-[var(--av-danger)]/30 bg-[var(--av-danger-soft)] p-6">
        <h2 className="font-semibold text-[var(--av-text)]">The case board could not load</h2>
        <p className="mt-1 text-sm text-[var(--av-text-secondary)]">{error}</p>
        <button
          type="button"
          onClick={onRetry}
          className="mt-4 inline-flex items-center gap-2 rounded-xl bg-[var(--av-primary)] px-4 py-2 text-sm font-medium text-white"
        >
          <RefreshCw size={15} aria-hidden="true" /> Try again
        </button>
      </div>
    )
  }

  const counts = board?.counts

  return (
    <div className="space-y-4">
      {counts && (
        <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
          {[
            { label: 'Open', value: counts.open, tone: 'primary' as Tone },
            { label: 'In progress', value: counts.active, tone: 'primary' as Tone },
            { label: 'Waiting', value: counts.waiting, tone: 'warning' as Tone },
            { label: 'SLA breached', value: counts.breached, tone: counts.breached > 0 ? 'danger' as Tone : 'success' as Tone },
          ].map((card) => (
            <div key={card.label} className="rounded-2xl bg-[var(--av-surface)] p-4 shadow-[var(--av-shadow-sm)]">
              <p className="text-xs font-medium uppercase tracking-wide text-[var(--av-text-muted)]">{card.label}</p>
              <p className={`mt-2 text-3xl font-semibold ${card.tone === 'danger' ? 'text-[var(--av-danger)]' : 'text-[var(--av-text)]'}`}>
                {card.value}
              </p>
            </div>
          ))}
        </div>
      )}

      <div className="flex flex-col gap-2 rounded-2xl bg-[var(--av-surface)] p-3 shadow-[var(--av-shadow-sm)] md:flex-row md:items-center">
        <label className="relative flex-1">
          <span className="sr-only">Search cases</span>
          <Search size={16} className="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 text-[var(--av-text-muted)]" aria-hidden="true" />
          <input
            value={query}
            onChange={(event) => setQuery(event.target.value)}
            placeholder="Search subject, number, customer or owner"
            className="w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] py-2 pl-9 pr-3 text-sm text-[var(--av-text)]"
          />
        </label>
        <label className="text-xs text-[var(--av-text-muted)]">
          <span className="sr-only">Filter by priority</span>
          <select
            value={priority}
            onChange={(event) => setPriority(event.target.value)}
            className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-sm text-[var(--av-text)]"
          >
            <option value="all">All priorities</option>
            {(board?.priorities ?? []).map((item) => <option key={item.key} value={item.key}>{item.label}</option>)}
          </select>
        </label>
        <label className="text-xs text-[var(--av-text-muted)]">
          <span className="sr-only">Filter by SLA</span>
          <select
            value={sla}
            onChange={(event) => setSla(event.target.value)}
            className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-sm text-[var(--av-text)]"
          >
            <option value="all">All SLA states</option>
            <option value="breached">Breached</option>
            <option value="at_risk">At risk</option>
            <option value="on_track">On track</option>
            <option value="met">Met</option>
          </select>
        </label>
        <label className="text-xs text-[var(--av-text-muted)]">
          <span className="sr-only">Filter by owner</span>
          <select
            value={assignee}
            onChange={(event) => setAssignee(event.target.value)}
            className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-sm text-[var(--av-text)]"
          >
            <option value="all">All owners</option>
            <option value="unassigned">Unassigned</option>
            {assignees.map(([id, name]) => <option key={id} value={id}>{name}</option>)}
          </select>
        </label>
      </div>

      {filtered.length === 0 && cases.length === 0 ? (
        <div className="rounded-2xl bg-[var(--av-surface)] shadow-[var(--av-shadow-sm)]">
          <EmptyState
            icon={Inbox}
            title="No support cases yet"
            description="Every case you open keeps its customer, owner, SLA clock and journey in one place."
            gamified
            milestone="Your first case"
            hint="Start with the last customer question you had to answer by memory."
            tip="A case can be linked to a CRM contact, a task and a knowledge article."
            action={{ label: 'Open the first case', onClick: onNew }}
          />
        </div>
      ) : (
        <div className="grid gap-3 overflow-x-auto md:grid-cols-2 xl:grid-cols-5">
          {groupCasesByStatus(filtered, statuses).map(({ status, cases: columnCases }) => (
            <section
              key={status.key}
              aria-label={`${status.label} cases`}
              onDragOver={(event) => { event.preventDefault(); setDragOver(status.key) }}
              onDragLeave={() => setDragOver((current) => (current === status.key ? null : current))}
              onDrop={(event) => {
                event.preventDefault()
                setDragOver(null)
                const id = event.dataTransfer.getData('text/support-case')
                if (id) onMove(id, status.key)
              }}
              className={`min-w-[240px] rounded-2xl p-2 transition ${
                dragOver === status.key
                  ? 'bg-[var(--av-primary-soft)] ring-2 ring-[var(--av-primary)]'
                  : 'bg-[var(--av-surface-2)]'
              }`}
            >
              <header className="flex items-center justify-between px-2 py-2">
                <h3 className="text-sm font-semibold text-[var(--av-text)]">{status.label}</h3>
                <span className="rounded-full bg-[var(--av-surface)] px-2 py-0.5 text-xs text-[var(--av-text-muted)]">
                  {columnCases.length}
                </span>
              </header>

              <div className="space-y-2">
                {columnCases.length === 0 && (
                  <p className="px-2 py-6 text-center text-xs text-[var(--av-text-muted)]">
                    {status.category === 'closed' ? 'Nothing closed yet' : 'Drop a case here'}
                  </p>
                )}

                {columnCases.map((item) => (
                  <CaseCard
                    key={item.id}
                    item={item}
                    statuses={statuses}
                    selected={selectedId === item.id}
                    onSelect={() => onSelect(item.id)}
                    onMove={(next) => onMove(item.id, next)}
                    role={role}
                  />
                ))}
              </div>
            </section>
          ))}
        </div>
      )}

      {filtered.length === 0 && cases.length > 0 && (
        <p className="text-center text-sm text-[var(--av-text-muted)]">No cases match these filters.</p>
      )}

      <div className="flex justify-end">
        <button
          type="button"
          onClick={onNew}
          className="inline-flex items-center gap-2 rounded-xl bg-[var(--av-primary)] px-4 py-2 text-sm font-medium text-white"
        >
          <Plus size={16} aria-hidden="true" /> New case
        </button>
      </div>
    </div>
  )
}

function CaseCard({
  item, statuses, selected, onSelect, onMove, role,
}: {
  item: SupportCase
  statuses: Array<{ key: string; label: string; category: string }>
  selected: boolean
  onSelect: () => void
  onMove: (status: string) => void
  role: string | null
}) {
  const progress = item.steps_total > 0 ? Math.round((item.steps_completed / item.steps_total) * 100) : 0
  const canClose = ['owner', 'admin', 'manager'].includes(role ?? '')
  return (
    <article
      draggable
      onDragStart={(event) => {
        event.dataTransfer.setData('text/support-case', item.id)
        event.dataTransfer.effectAllowed = 'move'
      }}
      className={`rounded-xl border bg-[var(--av-surface)] p-[var(--av-support-row-pad)] shadow-[var(--av-shadow-sm)] transition ${
        selected ? 'border-[var(--av-primary)] ring-1 ring-[var(--av-primary)]' : 'border-[var(--av-border)]'
      }`}
    >
      <button type="button" onClick={onSelect} className="w-full text-left">
        <div className="flex items-center justify-between gap-2">
          <span className="inline-flex items-center gap-1.5 text-[11px] font-medium text-[var(--av-text-muted)]">
            <span className={`h-2 w-2 rounded-full ${PRIORITY_DOT[item.priority] ?? 'bg-[var(--av-text-muted)]'}`} aria-hidden="true" />
            {item.ticket_number ?? item.id.slice(0, 8)}
          </span>
          <SlaChip state={item.sla_state} />
        </div>
        <h4 className="mt-2 line-clamp-2 text-sm font-medium text-[var(--av-text)]">{item.subject}</h4>
        <p className="mt-1 truncate text-xs text-[var(--av-text-secondary)]">
          {item.contact_name ?? item.customer_name ?? 'No customer'} · {item.source ?? 'in_app'}
        </p>
        <div className="mt-2 flex items-center justify-between text-[11px] text-[var(--av-text-muted)]">
          <span className="inline-flex items-center gap-1">
            <UserRound size={11} aria-hidden="true" />
            {item.assignee_name ?? 'Unassigned'}
          </span>
          <span>{item.reply_count} {item.reply_count === 1 ? 'reply' : 'replies'}</span>
        </div>
        <div className="mt-2 h-1.5 overflow-hidden rounded-full bg-[var(--av-surface-3)]" aria-hidden="true">
          <div className="h-full rounded-full bg-[var(--av-primary)]" style={{ width: `${progress}%` }} />
        </div>
      </button>

      <label className="mt-2 block text-[11px] text-[var(--av-text-muted)]">
        <span className="sr-only">Move case to another status</span>
        <select
          value={item.status}
          onChange={(event) => onMove(event.target.value)}
          className="w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-2 py-1 text-[11px] text-[var(--av-text)]"
        >
          {statuses
            .filter((status) => status.key !== item.status)
            .filter((status) => status.category !== 'closed' || canClose)
            .map((status) => <option key={status.key} value={status.key}>Move to {status.label}</option>)}
          <option value={item.status}>Current: {statuses.find((s) => s.key === item.status)?.label ?? item.status}</option>
        </select>
      </label>
    </article>
  )
}
