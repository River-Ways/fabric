import { useState } from 'react'
import {
  AlertTriangle, BookOpen, Check, FileText, MessageSquare, RefreshCw,
  Repeat, Sparkles, X,
} from 'lucide-react'
import {
  isConsequentialSuggestion,
  type SupportSuggestion,
} from '../../lib/support'

interface Props {
  suggestions: SupportSuggestion[]
  loading: boolean
  error: string | null
  role: string | null
  busy: boolean
  onGenerate: () => void
  onApply: (suggestion: SupportSuggestion) => void
  onDismiss: (suggestion: SupportSuggestion) => void
}

const KIND_META: Record<SupportSuggestion['kind'], { label: string; icon: typeof Sparkles }> = {
  summary: { label: 'Summary', icon: FileText },
  kb_recommendation: { label: 'Knowledge', icon: BookOpen },
  reply: { label: 'Suggested reply', icon: MessageSquare },
  next_action: { label: 'Next best action', icon: Sparkles },
  repeat_issue: { label: 'Repeat issue', icon: Repeat },
  escalation: { label: 'Escalation', icon: AlertTriangle },
}

function confidenceLabel(value: number | null): string {
  if (value === null || value === undefined) return 'Unrated'
  return `${Math.round(value * 100)}% confidence`
}

export default function SupportAiPanel({
  suggestions, loading, error, role, busy, onGenerate, onApply, onDismiss,
}: Props) {
  const [openEvidence, setOpenEvidence] = useState<string | null>(null)
  const manager = ['owner', 'admin', 'manager'].includes(role ?? '')

  return (
    <section aria-label="AI-assisted suggestions" className="space-y-3">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div>
          <h3 className="text-sm font-semibold text-[var(--av-text)]">Assist</h3>
          <p className="text-xs text-[var(--av-text-muted)]">
            Suggestions only. Nothing changes until you apply it, and the record keeps who approved it.
          </p>
        </div>
        <button
          type="button"
          onClick={onGenerate}
          disabled={loading}
          className="inline-flex items-center gap-2 rounded-xl border border-[var(--av-border)] px-3 py-2 text-sm font-medium text-[var(--av-text)] disabled:opacity-50"
        >
          <RefreshCw size={15} className={loading ? 'animate-spin' : ''} aria-hidden="true" />
          {suggestions.length ? 'Refresh' : 'Generate'}
        </button>
      </div>

      {error && (
        <p role="alert" className="rounded-xl bg-[var(--av-danger-soft)] px-3 py-2 text-sm text-[var(--av-danger)]">
          {error}
        </p>
      )}

      {loading && suggestions.length === 0 && (
        <div className="space-y-2" aria-busy="true">
          {[1, 2].map((i) => <div key={i} className="h-24 animate-pulse rounded-xl bg-[var(--av-surface-3)]" />)}
        </div>
      )}

      {!loading && suggestions.length === 0 && !error && (
        <div className="rounded-xl border border-dashed border-[var(--av-border)] p-4 text-sm text-[var(--av-text-secondary)]">
          No suggestions yet. Generate a summary, a knowledge match, a reply draft and the next action from this case's real data.
        </div>
      )}

      <div className="space-y-2">
        {suggestions.map((suggestion) => {
          const meta = KIND_META[suggestion.kind] ?? KIND_META.next_action
          const Icon = meta.icon
          const consequential = isConsequentialSuggestion(suggestion.action?.type)
          const needsManager = consequential && !manager
          return (
            <article key={suggestion.id} className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3">
              <div className="flex items-start justify-between gap-2">
                <div className="flex items-center gap-2">
                  <span className="inline-flex h-7 w-7 items-center justify-center rounded-lg bg-[var(--av-accent-soft)] text-[var(--av-accent-ink)]">
                    <Icon size={15} aria-hidden="true" />
                  </span>
                  <div>
                    <p className="text-sm font-medium text-[var(--av-text)]">{suggestion.title}</p>
                    <p className="text-[11px] uppercase tracking-wide text-[var(--av-text-muted)]">
                      {meta.label} · {confidenceLabel(suggestion.confidence)}
                    </p>
                  </div>
                </div>
                <span className="rounded-full bg-[var(--av-primary-soft)] px-2 py-0.5 text-[11px] font-medium text-[var(--av-primary)]">
                  Proposed
                </span>
              </div>

              <p className="mt-2 whitespace-pre-wrap text-sm text-[var(--av-text-secondary)]">{suggestion.body}</p>

              {suggestion.action?.type && (
                <p className="mt-2 text-[11px] text-[var(--av-text-muted)]">
                  Applying will: {describeAction(suggestion.action)}
                  {needsManager && ' · needs an owner, admin or manager'}
                </p>
              )}

              <div className="mt-3 flex flex-wrap items-center gap-2">
                <button
                  type="button"
                  onClick={() => onApply(suggestion)}
                  disabled={busy || needsManager}
                  className="inline-flex items-center gap-1.5 rounded-lg bg-[var(--av-primary)] px-3 py-1.5 text-xs font-medium text-white disabled:opacity-40"
                >
                  <Check size={13} aria-hidden="true" /> Apply
                </button>
                <button
                  type="button"
                  onClick={() => onDismiss(suggestion)}
                  disabled={busy}
                  className="inline-flex items-center gap-1.5 rounded-lg border border-[var(--av-border)] px-3 py-1.5 text-xs font-medium text-[var(--av-text-secondary)] disabled:opacity-40"
                >
                  <X size={13} aria-hidden="true" /> Dismiss
                </button>
                <button
                  type="button"
                  onClick={() => setOpenEvidence((current) => (current === suggestion.id ? null : suggestion.id))}
                  className="text-xs font-medium text-[var(--av-primary)]"
                  aria-expanded={openEvidence === suggestion.id}
                >
                  {openEvidence === suggestion.id ? 'Hide evidence' : 'Why this?'}
                </button>
              </div>

              {openEvidence === suggestion.id && (
                <dl className="mt-3 space-y-1 rounded-lg bg-[var(--av-surface-2)] p-3 text-[11px] text-[var(--av-text-secondary)]">
                  {Object.entries(suggestion.evidence ?? {}).map(([key, value]) => (
                    <div key={key} className="flex gap-2">
                      <dt className="w-28 shrink-0 font-medium text-[var(--av-text-muted)]">{key.replace(/_/g, ' ')}</dt>
                      <dd className="min-w-0 break-words">{formatEvidence(value)}</dd>
                    </div>
                  ))}
                  {Object.keys(suggestion.evidence ?? {}).length === 0 && <p>No extra evidence recorded.</p>}
                </dl>
              )}
            </article>
          )
        })}
      </div>
    </section>
  )
}

function describeAction(action: Record<string, unknown>): string {
  switch (action.type) {
    case 'draft_reply': return 'add a customer-visible reply'
    case 'internal_note': return 'add an internal note'
    case 'assign': return `assign the case to ${String(action.staff_name ?? 'a team member')}`
    case 'escalate': return 'raise the priority to urgent and notify managers'
    case 'set_priority': return `set priority to ${String(action.priority ?? 'the proposed value')}`
    case 'advance_stage': return `complete the "${String(action.stage_key ?? '')}" journey stage`
    case 'link_kb': return 'link the matching knowledge article'
    default: return 'record the suggestion'
  }
}

function formatEvidence(value: unknown): string {
  if (value === null || value === undefined) return '—'
  if (typeof value === 'string' || typeof value === 'number' || typeof value === 'boolean') return String(value)
  try {
    return JSON.stringify(value)
  } catch {
    return String(value)
  }
}
