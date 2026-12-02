import { useEffect, useState } from 'react'
import {
  AlertTriangle, ArrowLeft, CheckCircle2, Clock, Link2, Lock, MessageSquare,
  Plus, Send, Sparkles, UserRound, X,
} from 'lucide-react'
import { formatDateTime } from '../../lib/format'
import SupportAiPanel from './SupportAiPanel'
import {
  canTransition, canAdvanceStep, linkSupportCase, searchSupportContacts, slaTone, SLA_STATE_LABEL,
  type SupportCaseDetail, type SupportContactOption, type SupportPriority,
  type SupportStaffOption, type SupportStatus, type SupportStep, type SupportSuggestion,
  type Tone,
} from '../../lib/support'

interface Props {
  detail: SupportCaseDetail | null
  loading: boolean
  error: string | null
  role: string | null
  businessId: string
  staffOptions: SupportStaffOption[]
  statuses: SupportStatus[]
  priorities: SupportPriority[]
  busy: boolean
  aiLoading: boolean
  aiError: string | null
  onClose: () => void
  onRetry: () => void
  onStatus: (status: string) => void
  onAssign: (staffId: string | null) => void
  onEscalate: (reason: string) => void
  onReply: (content: string, internal: boolean) => Promise<boolean>
  onAdvance: (step: SupportStep, approve: boolean) => void
  onSuggestionApply: (suggestion: SupportSuggestion) => void
  onSuggestionDismiss: (suggestion: SupportSuggestion) => void
  onGenerateSuggestions: () => void
  onCreateTask: () => void
  onSatisfaction: (rating: number | null) => void
}

type Tab = 'conversation' | 'journey' | 'assist' | 'activity' | 'context'

const TONE_CLASS: Record<Tone, string> = {
  success: 'bg-[var(--av-success-soft)] text-[var(--av-success)]',
  warning: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]',
  danger: 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]',
  primary: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]',
  muted: 'bg-[var(--av-surface-3)] text-[var(--av-text-muted)]',
}

const TABS: Array<{ key: Tab; label: string }> = [
  { key: 'conversation', label: 'Conversation' },
  { key: 'journey', label: 'Journey' },
  { key: 'assist', label: 'Assist' },
  { key: 'context', label: 'Context' },
  { key: 'activity', label: 'Activity' },
]

export default function CaseDetailPanel({
  detail, loading, error, role, businessId, staffOptions, statuses, priorities,
  busy, aiLoading, aiError, onClose, onRetry, onStatus, onAssign, onEscalate,
  onReply, onAdvance, onSuggestionApply, onSuggestionDismiss, onGenerateSuggestions,
  onCreateTask, onSatisfaction,
}: Props) {
  const [tab, setTab] = useState<Tab>('conversation')
  const [reply, setReply] = useState('')
  const [internal, setInternal] = useState(false)
  const [escalating, setEscalating] = useState(false)
  const [reason, setReason] = useState('')
  const [contactQuery, setContactQuery] = useState('')
  const [contactResults, setContactResults] = useState<SupportContactOption[]>([])
  const [linkMessage, setLinkMessage] = useState<string | null>(null)
  const [linkType, setLinkType] = useState('deal')
  const [linkId, setLinkId] = useState('')

  useEffect(() => {
    setTab('conversation')
    setReply('')
    setInternal(false)
    setEscalating(false)
    setReason('')
    setLinkMessage(null)
    setLinkId('')
  }, [detail?.case.id])

  useEffect(() => {
    if (tab !== 'context' || !contactQuery.trim()) {
      setContactResults([])
      return
    }
    let active = true
    const timer = window.setTimeout(async () => {
      const results = await searchSupportContacts(businessId, contactQuery)
      if (active) setContactResults(results)
    }, 250)
    return () => { active = false; window.clearTimeout(timer) }
  }, [contactQuery, tab, businessId])

  if (loading && !detail) {
    return (
      <div className="space-y-3" aria-busy="true" aria-label="Loading case">
        <div className="h-28 animate-pulse rounded-2xl bg-[var(--av-surface-3)]" />
        <div className="h-64 animate-pulse rounded-2xl bg-[var(--av-surface-3)]" />
      </div>
    )
  }

  if (error && !detail) {
    return (
      <div role="alert" className="rounded-2xl border border-[var(--av-danger)]/30 bg-[var(--av-danger-soft)] p-6">
        <h2 className="font-semibold text-[var(--av-text)]">This case could not load</h2>
        <p className="mt-1 text-sm text-[var(--av-text-secondary)]">{error}</p>
        <div className="mt-4 flex gap-2">
          <button type="button" onClick={onRetry} className="rounded-xl bg-[var(--av-primary)] px-4 py-2 text-sm font-medium text-white">Try again</button>
          <button type="button" onClick={onClose} className="rounded-xl border border-[var(--av-border)] px-4 py-2 text-sm">Close</button>
        </div>
      </div>
    )
  }

  if (!detail) return null

  const item = detail.case
  const currentCategory = statuses.find((status) => status.key === item.status)?.category ?? null
  const priorityLabel = priorities.find((priority) => priority.key === item.priority)?.label ?? item.priority
  const journeySteps = detail.journey ?? []
  const completed = journeySteps.filter((step) => step.status === 'completed').length
  const activeStep = journeySteps.find((step) => step.status === 'active') ?? null
  const manager = ['owner', 'admin', 'manager'].includes(role ?? '')

  async function submitReply() {
    const text = reply.trim()
    if (!text) return
    const ok = await onReply(text, internal)
    if (ok) {
      setReply('')
      setInternal(false)
    }
  }

  return (
    <div className="flex h-full flex-col overflow-hidden rounded-2xl bg-[var(--av-surface)] shadow-[var(--av-shadow-md)]">
      <header className="border-b border-[var(--av-border)] p-[var(--av-support-row-pad)]">
        <div className="flex items-start justify-between gap-3">
          <button type="button" onClick={onClose} className="mt-1 rounded-lg p-1 text-[var(--av-text-muted)] hover:bg-[var(--av-surface-2)]" aria-label="Back to the case board">
            <ArrowLeft size={18} aria-hidden="true" />
          </button>
          <div className="min-w-0 flex-1">
            <p className="text-[11px] font-medium uppercase tracking-wide text-[var(--av-text-muted)]">
              {item.ticket_number ?? item.id.slice(0, 8)} · {item.source ?? 'in_app'}
            </p>
            <h2 className="mt-0.5 truncate text-lg font-semibold text-[var(--av-text)]">{item.subject}</h2>
            <div className="mt-1 flex flex-wrap items-center gap-2 text-[11px]">
              <span className={`rounded-full px-2 py-0.5 font-medium ${TONE_CLASS[slaTone(detail.sla_state)]}`}>
                Resolution {SLA_STATE_LABEL[detail.sla_state]}
              </span>
              <span className={`rounded-full px-2 py-0.5 font-medium ${TONE_CLASS[slaTone(detail.first_response_state)]}`}>
                First response {SLA_STATE_LABEL[detail.first_response_state]}
              </span>
              <span className="rounded-full bg-[var(--av-surface-3)] px-2 py-0.5 text-[var(--av-text-secondary)]">{priorityLabel} priority</span>
              {item.escalated_at && (
                <span className="inline-flex items-center gap-1 rounded-full bg-[var(--av-danger-soft)] px-2 py-0.5 font-medium text-[var(--av-danger)]">
                  <AlertTriangle size={11} aria-hidden="true" /> Escalated
                </span>
              )}
            </div>
          </div>
          <button type="button" onClick={onClose} className="rounded-lg p-1 text-[var(--av-text-muted)] hover:bg-[var(--av-surface-2)]" aria-label="Close case panel">
            <X size={18} aria-hidden="true" />
          </button>
        </div>

        <div className="mt-3 grid gap-2 sm:grid-cols-2">
          <label className="text-[11px] text-[var(--av-text-muted)]">
            Status
            <select
              value={item.status}
              onChange={(event) => onStatus(event.target.value)}
              disabled={busy}
              className="mt-1 w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-sm text-[var(--av-text)]"
            >
              {statuses
                .filter((status) => status.key === item.status || canTransition(currentCategory, status.category, role).allowed)
                .map((status) => (
                  <option key={status.key} value={status.key}>{status.label}</option>
                ))}
            </select>
          </label>
          <label className="text-[11px] text-[var(--av-text-muted)]">
            Owner
            <select
              value={item.assignee_id ?? ''}
              onChange={(event) => onAssign(event.target.value || null)}
              disabled={busy}
              className="mt-1 w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-sm text-[var(--av-text)]"
            >
              <option value="">Unassigned</option>
              {staffOptions.map((member) => (
                <option key={member.id} value={member.id}>{member.name}</option>
              ))}
            </select>
          </label>
        </div>

        <div className="mt-3 flex flex-wrap gap-2">
          <button
            type="button"
            onClick={onCreateTask}
            disabled={busy}
            className="inline-flex items-center gap-1.5 rounded-lg border border-[var(--av-border)] px-3 py-1.5 text-xs font-medium text-[var(--av-text)] disabled:opacity-50"
          >
            <Plus size={13} aria-hidden="true" /> Follow-up task
          </button>
          <button
            type="button"
            onClick={() => setEscalating((value) => !value)}
            disabled={busy}
            className="inline-flex items-center gap-1.5 rounded-lg border border-[var(--av-border)] px-3 py-1.5 text-xs font-medium text-[var(--av-text)] disabled:opacity-50"
          >
            <AlertTriangle size={13} aria-hidden="true" /> Escalate
          </button>
          <span className="inline-flex items-center gap-1.5 rounded-lg bg-[var(--av-surface-2)] px-3 py-1.5 text-xs text-[var(--av-text-muted)]">
            <CheckCircle2 size={13} aria-hidden="true" /> Journey {completed}/{journeySteps.length || 0}
          </span>
        </div>

        {escalating && (
          <div className="mt-2 flex flex-col gap-2 rounded-xl bg-[var(--av-danger-soft)] p-2 sm:flex-row">
            <input
              value={reason}
              onChange={(event) => setReason(event.target.value)}
              placeholder="Why is this being escalated?"
              className="flex-1 rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-1.5 text-sm"
            />
            <button
              type="button"
              onClick={() => { onEscalate(reason); setEscalating(false); setReason('') }}
              className="rounded-lg bg-[var(--av-danger)] px-3 py-1.5 text-xs font-medium text-white"
            >
              Confirm escalation
            </button>
          </div>
        )}
      </header>

      <div className="border-b border-[var(--av-border)] px-3">
        <div role="tablist" aria-label="Case sections" className="flex gap-1 overflow-x-auto">
          {TABS.map((entry) => (
            <button
              key={entry.key}
              role="tab"
              aria-selected={tab === entry.key}
              onClick={() => setTab(entry.key)}
              className={`whitespace-nowrap border-b-2 px-3 py-2 text-xs font-medium ${
                tab === entry.key
                  ? 'border-[var(--av-primary)] text-[var(--av-text)]'
                  : 'border-transparent text-[var(--av-text-muted)]'
              }`}
            >
              {entry.label}
              {entry.key === 'assist' && detail.suggestions.length > 0 && (
                <span className="ml-1 rounded-full bg-[var(--av-primary-soft)] px-1.5 text-[10px] text-[var(--av-primary)]">{detail.suggestions.length}</span>
              )}
            </button>
          ))}
        </div>
      </div>

      <div className="min-h-0 flex-1 overflow-y-auto p-[var(--av-support-row-pad)]">
        {tab === 'conversation' && (
          <div className="space-y-3">
            <div className="rounded-xl bg-[var(--av-surface-2)] p-3">
              <p className="text-xs font-medium text-[var(--av-text-muted)]">Customer</p>
              <p className="mt-1 text-sm font-medium text-[var(--av-text)]">
                {detail.contact?.name ?? item.customer_name ?? 'No customer record'}
              </p>
              <p className="text-xs text-[var(--av-text-secondary)]">
                {detail.contact?.email ?? item.customer_email ?? 'No email'} · {detail.contact?.company ?? 'No company'}
              </p>
              <div className="mt-2 flex flex-wrap items-center gap-2 text-[11px] text-[var(--av-text-muted)]">
                <span className="inline-flex items-center gap-1"><Clock size={11} aria-hidden="true" /> Opened {formatDateTime(new Date(item.created_at))}</span>
                <span className="inline-flex items-center gap-1"><UserRound size={11} aria-hidden="true" /> {detail.assignee_name ?? 'Unassigned'}</span>
              </div>
              <label className="mt-2 block text-[11px] text-[var(--av-text-muted)]">
                Customer satisfaction
                <select
                  value={item.satisfaction_rating ?? ''}
                  onChange={(event) => onSatisfaction(event.target.value ? Number(event.target.value) : null)}
                  className="ml-2 rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-2 py-1 text-xs"
                >
                  <option value="">Not rated</option>
                  {[1, 2, 3, 4, 5].map((value) => <option key={value} value={value}>{value} / 5</option>)}
                </select>
              </label>
            </div>

            {item.description && (
              <div className="rounded-xl border border-[var(--av-border)] p-3">
                <p className="whitespace-pre-wrap text-sm text-[var(--av-text-secondary)]">{item.description}</p>
              </div>
            )}

            <div className="space-y-2">
              {detail.replies.length === 0 && (
                <p className="rounded-xl border border-dashed border-[var(--av-border)] p-[var(--av-support-row-pad)] text-sm text-[var(--av-text-muted)]">
                  No replies yet. The first staff reply starts the first-response clock.
                </p>
              )}
              {detail.replies.map((entry) => (
                <article
                  key={entry.id}
                  className={`rounded-xl p-3 ${
                    entry.is_internal
                      ? 'bg-[var(--av-warning-soft)]'
                      : entry.sender_type === 'staff'
                        ? 'bg-[var(--av-primary-soft)]'
                        : 'bg-[var(--av-surface-2)]'
                  }`}
                >
                  <div className="flex items-center justify-between gap-2 text-[11px] text-[var(--av-text-muted)]">
                    <span className="font-medium text-[var(--av-text)]">
                      {entry.sender_name}
                      {entry.is_internal && (
                        <span className="ml-2 inline-flex items-center gap-1 rounded-full bg-[var(--av-warning)]/15 px-1.5 py-0.5 text-[10px] text-[var(--av-warning)]">
                          <Lock size={9} aria-hidden="true" /> Internal
                        </span>
                      )}
                    </span>
                    <span>{formatDateTime(new Date(entry.created_at))}</span>
                  </div>
                  <p className="mt-1 whitespace-pre-wrap text-sm text-[var(--av-text-secondary)]">{entry.content}</p>
                </article>
              ))}
            </div>

            <div className="rounded-xl border border-[var(--av-border)] p-3">
              <label className="sr-only" htmlFor="support-reply">Reply</label>
              <textarea
                id="support-reply"
                value={reply}
                onChange={(event) => setReply(event.target.value)}
                rows={3}
                placeholder="Write a reply…"
                className="w-full resize-none rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-sm"
                onKeyDown={(event) => {
                  if (event.key === 'Enter' && (event.metaKey || event.ctrlKey)) void submitReply()
                }}
              />
              <div className="mt-2 flex flex-wrap items-center justify-between gap-2">
                <label className="inline-flex items-center gap-1.5 text-xs text-[var(--av-text-secondary)]">
                  <input type="checkbox" checked={internal} onChange={(event) => setInternal(event.target.checked)} />
                  Internal note
                </label>
                <button
                  type="button"
                  onClick={() => void submitReply()}
                  disabled={!reply.trim() || busy}
                  className="inline-flex items-center gap-1.5 rounded-lg bg-[var(--av-primary)] px-3 py-1.5 text-xs font-medium text-white disabled:opacity-40"
                >
                  <Send size={13} aria-hidden="true" /> Send
                </button>
              </div>
            </div>
          </div>
        )}

        {tab === 'journey' && (
          <div className="space-y-3">
            {journeySteps.length === 0 && (
              <p className="rounded-xl border border-dashed border-[var(--av-border)] p-[var(--av-support-row-pad)] text-sm text-[var(--av-text-muted)]">
                No journey steps exist on this case yet.
              </p>
            )}
            {journeySteps.map((step, index) => {
              const isActive = step.status === 'active'
              return (
                <div key={step.id} className="flex gap-3">
                  <div className="flex flex-col items-center">
                    <span className={`flex h-7 w-7 items-center justify-center rounded-full text-xs font-semibold ${
                      step.status === 'completed'
                        ? 'bg-[var(--av-success-soft)] text-[var(--av-success)]'
                        : isActive
                          ? 'bg-[var(--av-primary)] text-white'
                          : 'bg-[var(--av-surface-3)] text-[var(--av-text-muted)]'
                    }`}>
                      {step.status === 'completed' ? <CheckCircle2 size={14} aria-hidden="true" /> : index + 1}
                    </span>
                    {index < journeySteps.length - 1 && <span className="my-1 h-full w-px flex-1 bg-[var(--av-border)]" />}
                  </div>
                  <div className="flex-1 rounded-xl border border-[var(--av-border)] p-3">
                    <div className="flex flex-wrap items-center justify-between gap-2">
                      <div>
                        <p className="text-sm font-medium text-[var(--av-text)]">{step.stage_key.replace(/_/g, ' ')}</p>
                        <p className="text-[11px] text-[var(--av-text-muted)]">
                          {step.assignee_name ?? 'Unassigned'} · {step.status}
                          {step.due_at && ` · due ${formatDateTime(new Date(step.due_at))}`}
                        </p>
                      </div>
                      <div className="flex items-center gap-2">
                        {step.approval_required && step.status !== 'completed' && (
                          <span className="inline-flex items-center gap-1 rounded-full bg-[var(--av-warning-soft)] px-2 py-0.5 text-[10px] font-medium text-[var(--av-warning)]">
                            <Lock size={9} aria-hidden="true" /> Needs approval
                          </span>
                        )}
                        {canAdvanceStep(step) && (
                          step.approval_required ? (
                            <button
                              type="button"
                              onClick={() => onAdvance(step, true)}
                              disabled={busy || !manager}
                              title={manager ? undefined : 'Only an owner, admin or manager may approve this stage'}
                              className="rounded-lg bg-[var(--av-primary)] px-2 py-1 text-[11px] font-medium text-white disabled:opacity-50"
                            >
                              Approve & complete
                            </button>
                          ) : (
                            <button
                              type="button"
                              onClick={() => onAdvance(step, false)}
                              disabled={busy}
                              className="rounded-lg border border-[var(--av-border)] px-2 py-1 text-[11px] font-medium text-[var(--av-text)] disabled:opacity-50"
                            >
                              Complete
                            </button>
                          )
                        )}
                        {step.approved_at && (
                          <span className="text-[10px] text-[var(--av-success)]">
                            Approved {formatDateTime(new Date(step.approved_at))}
                          </span>
                        )}
                      </div>
                    </div>
                    {step.note && <p className="mt-2 text-xs text-[var(--av-text-secondary)]">{step.note}</p>}
                  </div>
                </div>
              )
            })}
            {activeStep && (
              <p className="text-xs text-[var(--av-text-muted)]">
                The active stage is <strong>{activeStep.stage_key.replace(/_/g, ' ')}</strong>. Completing it activates the next step.
              </p>
            )}
          </div>
        )}

        {tab === 'assist' && (
          <SupportAiPanel
            suggestions={detail.suggestions}
            loading={aiLoading}
            error={aiError}
            role={role}
            busy={busy}
            onGenerate={onGenerateSuggestions}
            onApply={onSuggestionApply}
            onDismiss={onSuggestionDismiss}
          />
        )}

        {tab === 'context' && (
          <div className="space-y-3">
            <div className="rounded-xl border border-[var(--av-border)] p-3">
              <h3 className="text-sm font-semibold text-[var(--av-text)]">Linked records</h3>
              <ul className="mt-2 space-y-1 text-xs text-[var(--av-text-secondary)]">
                <li>Contact: {item.contact_id ? (detail.contact?.name ?? item.contact_id) : 'Not linked'}</li>
                <li>Deal: {item.deal_id ?? 'Not linked'}</li>
                <li>Invoice: {item.invoice_id ?? 'Not linked'}</li>
                <li>Task: {item.task_id ?? 'Not linked'}</li>
                <li>Project: {item.project_id ?? 'Not linked'}</li>
                <li>Conversation: {item.conversation_id ?? 'Not linked'}</li>
              </ul>
            </div>

            <div className="rounded-xl border border-[var(--av-border)] p-3">
              <h3 className="text-sm font-semibold text-[var(--av-text)]">Link a CRM contact</h3>
              <p className="mt-1 text-xs text-[var(--av-text-muted)]">
                The contact must belong to this workspace. Linking keeps one customer identity instead of a duplicate.
              </p>
              <input
                value={contactQuery}
                onChange={(event) => setContactQuery(event.target.value)}
                placeholder="Search contacts by name"
                className="mt-2 w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-sm"
              />
              {contactResults.length > 0 && (
                <ul className="mt-2 divide-y divide-[var(--av-border)]">
                  {contactResults.map((contact) => (
                    <li key={contact.id} className="flex items-center justify-between gap-2 py-2 text-xs">
                      <span>
                        <span className="font-medium text-[var(--av-text)]">{contact.name}</span>
                        <span className="ml-2 text-[var(--av-text-muted)]">{contact.email ?? contact.company ?? ''}</span>
                      </span>
                      <button
                        type="button"
                        onClick={async () => {
                          const result = await linkSupportCase(item.id, 'contact', contact.id)
                          setLinkMessage(result.ok ? 'Contact linked.' : (result.error ?? 'Could not link contact.'))
                          if (result.ok) onRetry()
                        }}
                        className="inline-flex items-center gap-1 rounded-lg border border-[var(--av-border)] px-2 py-1 font-medium"
                      >
                        <Link2 size={11} aria-hidden="true" /> Link
                      </button>
                    </li>
                  ))}
                </ul>
              )}
              {linkMessage && <p className="mt-2 text-xs text-[var(--av-text-secondary)]">{linkMessage}</p>}
            </div>

            <div className="rounded-xl border border-[var(--av-border)] p-3">
              <h3 className="text-sm font-semibold text-[var(--av-text)]">Link another record</h3>
              <p className="mt-1 text-xs text-[var(--av-text-muted)]">
                Link an existing deal, invoice, task, project or conversation by its record id. The server verifies it belongs to this workspace.
              </p>
              <div className="mt-2 flex flex-col gap-2 sm:flex-row">
                <select
                  value={linkType}
                  onChange={(event) => setLinkType(event.target.value)}
                  aria-label="Record type"
                  className="rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-sm"
                >
                  {['deal', 'invoice', 'task', 'project', 'conversation'].map((value) => (
                    <option key={value} value={value}>{value}</option>
                  ))}
                </select>
                <input
                  value={linkId}
                  onChange={(event) => setLinkId(event.target.value)}
                  placeholder="Record id"
                  aria-label="Record id"
                  className="flex-1 rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-sm"
                />
                <button
                  type="button"
                  onClick={async () => {
                    if (!linkId.trim()) { setLinkMessage('Enter the record id first.'); return }
                    const result = await linkSupportCase(item.id, linkType, linkId.trim())
                    setLinkMessage(result.ok ? `${linkType} linked.` : (result.error ?? 'Could not link that record.'))
                    if (result.ok) { setLinkId(''); onRetry() }
                  }}
                  className="inline-flex items-center justify-center gap-1.5 rounded-lg bg-[var(--av-primary)] px-3 py-2 text-sm font-medium text-white"
                >
                  <Link2 size={13} aria-hidden="true" /> Link
                </button>
              </div>
            </div>

            <div className="rounded-xl border border-[var(--av-border)] p-3">
              <h3 className="text-sm font-semibold text-[var(--av-text)]">Conversation</h3>
              <p className="mt-1 text-xs text-[var(--av-text-muted)]">
                A live-chat conversation can be attached to this case by its id through the link API. The record stays canonical: one conversation, one case, no copy.
              </p>
            </div>
          </div>
        )}

        {tab === 'activity' && (
          <ol className="space-y-2">
            {detail.activity.length === 0 && (
              <p className="rounded-xl border border-dashed border-[var(--av-border)] p-[var(--av-support-row-pad)] text-sm text-[var(--av-text-muted)]">No activity recorded yet.</p>
            )}
            {detail.activity.map((entry) => (
              <li key={entry.id} className="rounded-xl bg-[var(--av-surface-2)] p-3">
                <div className="flex items-center justify-between gap-2">
                  <p className="text-xs font-medium text-[var(--av-text)]">{entry.action.replace(/_/g, ' ')}</p>
                  <span className="text-[11px] text-[var(--av-text-muted)]">{formatDateTime(new Date(entry.created_at))}</span>
                </div>
                {entry.details && Object.keys(entry.details).length > 0 && (
                  <pre className="mt-1 overflow-x-auto whitespace-pre-wrap text-[11px] text-[var(--av-text-secondary)]">
                    {JSON.stringify(entry.details, null, 2)}
                  </pre>
                )}
              </li>
            ))}
          </ol>
        )}
      </div>

      {busy && (
        <div className="border-t border-[var(--av-border)] px-4 py-2 text-xs text-[var(--av-text-muted)]" role="status">
          Saving…
        </div>
      )}
    </div>
  )
}
