// Support Command Centre
//
// This replaces the old two-pane ticket list. It is the same module and the same
// canonical `tickets` records — Cases, Journey, Insights and Settings are views
// over one case lifecycle, not four products.

import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { useSearchParams } from 'react-router-dom'
import { LifeBuoy, Plus, RefreshCw, Settings2, Sparkles, X } from 'lucide-react'
import EntitlementGate from '../components/EntitlementGate'
import { useToast } from '../components/Toast'
import { useAuth } from '../lib/AuthContext'
import { useBusiness } from '../lib/BusinessContext'
import CaseBoard from '../components/support/CaseBoard'
import CaseDetailPanel from '../components/support/CaseDetailPanel'
import JourneyPanel from '../components/support/JourneyPanel'
import SupportInsightsPanel from '../components/support/SupportInsightsPanel'
import SupportSettingsPanel from '../components/support/SupportSettingsPanel'
import SupportAppearanceMenu from '../components/support/SupportAppearanceMenu'
import {
  advanceSupportStage,
  applySupportSuggestion,
  assignSupportCase,
  canTransition,
  createSupportCase,
  createSupportTask,
  dismissSupportSuggestion,
  escalateSupportCase,
  fetchSupportBoard,
  fetchSupportCaseDetail,
  fetchSupportConfig,
  fetchSupportInsights,
  fetchSupportStaff,
  fetchSupportSuggestions,
  isConsequentialSuggestion,
  isDetailForSelection,
  resolveActiveCase,
  searchSupportContacts,
  sendSupportReply,
  setSupportSatisfaction,
  transitionSupportCase,
  type CreateSupportCaseInput,
  type SupportBoard,
  type SupportCaseDetail,
  type SupportConfig,
  type SupportContactOption,
  type SupportInsights,
  type SupportStaffOption,
  type SupportStep,
  type SupportSuggestion,
} from '../lib/support'

type Tab = 'cases' | 'journey' | 'insights' | 'settings'

const TABS: Array<{ key: Tab; label: string }> = [
  { key: 'cases', label: 'Cases' },
  { key: 'journey', label: 'Journey' },
  { key: 'insights', label: 'Insights' },
  { key: 'settings', label: 'Settings' },
]

interface NewCaseForm {
  subject: string
  description: string
  priority: string
  source: string
  category: string
  contactId: string
  customerName: string
  customerEmail: string
  assigneeId: string
}

const EMPTY_FORM: NewCaseForm = {
  subject: '',
  description: '',
  priority: 'medium',
  source: 'in_app',
  category: '',
  contactId: '',
  customerName: '',
  customerEmail: '',
  assigneeId: '',
}

function defaultPriority(config: SupportConfig | null): string {
  return config?.priorities.find((priority) => priority.is_default)?.key
    ?? config?.priorities[0]?.key
    ?? 'medium'
}

export default function Tickets() {
  const { staff } = useAuth()
  const { activeBusinessId } = useBusiness()
  const { showToast } = useToast()
  const [searchParams, setSearchParams] = useSearchParams()

  const businessId = activeBusinessId ?? staff?.business_id ?? null
  const role = staff?.role ?? null
  const userId = staff?.user_id ?? staff?.user?.id ?? null

  const [tab, setTab] = useState<Tab>('cases')
  const [board, setBoard] = useState<SupportBoard | null>(null)
  const [boardLoading, setBoardLoading] = useState(true)
  const [boardError, setBoardError] = useState<string | null>(null)
  const [selectedId, setSelectedId] = useState<string | null>(searchParams.get('case'))
  const [detail, setDetail] = useState<SupportCaseDetail | null>(null)
  const [detailLoading, setDetailLoading] = useState(false)
  const [detailError, setDetailError] = useState<string | null>(null)
  const detailRequestRef = useRef(0)
  const [staffOptions, setStaffOptions] = useState<SupportStaffOption[]>([])
  const [config, setConfig] = useState<SupportConfig | null>(null)
  const [insights, setInsights] = useState<SupportInsights | null>(null)
  const [insightsLoading, setInsightsLoading] = useState(false)
  const [insightsError, setInsightsError] = useState<string | null>(null)
  const [days, setDays] = useState(30)
  const [busy, setBusy] = useState(false)
  const [aiLoading, setAiLoading] = useState(false)
  const [aiError, setAiError] = useState<string | null>(null)
  const [showNewCase, setShowNewCase] = useState(false)
  const [form, setForm] = useState<NewCaseForm>(EMPTY_FORM)
  const [contactQuery, setContactQuery] = useState('')
  const [contactResults, setContactResults] = useState<SupportContactOption[]>([])
  const [creating, setCreating] = useState(false)

  const loadBoard = useCallback(async () => {
    if (!businessId) return
    setBoardLoading(true)
    setBoardError(null)
    const next = await fetchSupportBoard(businessId)
    if (next) {
      setBoard(next)
    } else {
      setBoardError('The board request did not return data. The support migration may not be applied yet, or the session may have expired.')
    }
    setBoardLoading(false)
  }, [businessId])

  const loadDetail = useCallback(async (caseId: string) => {
    const requestId = ++detailRequestRef.current
    setDetailLoading(true)
    setDetailError(null)
    const next = await fetchSupportCaseDetail(caseId)
    if (requestId !== detailRequestRef.current) return
    if (next && next.case.id === caseId) {
      setDetail(next)
    } else {
      setDetail(null)
      setDetailError('This case could not be loaded. It may belong to another workspace, or the support migration may not be applied yet.')
    }
    setDetailLoading(false)
  }, [])

  const loadConfig = useCallback(async () => {
    if (!businessId) return
    const next = await fetchSupportConfig(businessId)
    setConfig(next)
  }, [businessId])

  const loadInsights = useCallback(async () => {
    if (!businessId) return
    setInsightsLoading(true)
    setInsightsError(null)
    const next = await fetchSupportInsights(businessId, days)
    if (next) setInsights(next)
    else setInsightsError('Insights could not be loaded. The support migration may not be applied yet.')
    setInsightsLoading(false)
  }, [businessId, days])

  useEffect(() => {
    void loadBoard()
  }, [loadBoard])

  useEffect(() => {
    if (!businessId) return
    void fetchSupportStaff(businessId).then(setStaffOptions)
    void loadConfig()
  }, [businessId, loadConfig])

  useEffect(() => {
    if (selectedId) void loadDetail(selectedId)
  }, [selectedId, loadDetail])

  useEffect(() => {
    if (tab === 'insights') void loadInsights()
  }, [tab, loadInsights])

  useEffect(() => {
    if (!showNewCase || !businessId || !contactQuery.trim()) {
      setContactResults([])
      return
    }
    let active = true
    const timer = window.setTimeout(async () => {
      const results = await searchSupportContacts(businessId, contactQuery)
      if (active) setContactResults(results)
    }, 250)
    return () => { active = false; window.clearTimeout(timer) }
  }, [contactQuery, showNewCase, businessId])

  const statuses = board?.statuses ?? []
  const priorities = board?.priorities ?? []

  const activeCase = useMemo(
    () => resolveActiveCase(selectedId, detail),
    [selectedId, detail],
  )
  const detailMatchesSelection = isDetailForSelection(selectedId, detail)

  function selectCase(caseId: string | null) {
    if (caseId !== selectedId) {
      setDetail(null)
      setDetailLoading(Boolean(caseId))
      setDetailError(null)
    }
    setSelectedId(caseId)
    setAiError(null)
    if (caseId) {
      setSearchParams({ case: caseId }, { replace: true })
    } else {
      setSearchParams({}, { replace: true })
    }
  }

  async function withBusy<T>(action: () => Promise<T>): Promise<T | null> {
    setBusy(true)
    try {
      return await action()
    } finally {
      setBusy(false)
    }
  }

  async function moveCase(caseId: string, status: string) {
    const item = board?.cases.find((entry) => entry.id === caseId)
    const from = statuses.find((entry) => entry.key === item?.status)?.category ?? null
    const to = statuses.find((entry) => entry.key === status)?.category ?? null
    const guard = canTransition(from, to, role)
    if (!guard.allowed) {
      showToast(guard.reason ?? 'That move is not allowed.', 'error')
      return
    }
    await withBusy(async () => {
      const result = await transitionSupportCase(caseId, status)
      if (!result.ok) {
        showToast(result.error ?? 'The status could not be changed.', 'error')
        return
      }
      showToast('Case moved.', 'success')
      await loadBoard()
      if (selectedId === caseId) await loadDetail(caseId)
    })
  }

  async function changeStatus(status: string) {
    if (!activeCase) return
    await moveCase(activeCase.id, status)
  }

  async function changeAssignee(assigneeId: string | null) {
    if (!activeCase) return
    await withBusy(async () => {
      const result = await assignSupportCase(activeCase.id, assigneeId)
      if (!result.ok) {
        showToast(result.error ?? 'The case could not be reassigned.', 'error')
        return
      }
      showToast(assigneeId ? 'Case reassigned.' : 'Case unassigned.', 'success')
      await loadBoard()
      await loadDetail(activeCase.id)
    })
  }

  async function escalate(reason: string) {
    if (!activeCase) return
    await withBusy(async () => {
      const result = await escalateSupportCase(activeCase.id, reason)
      if (!result.ok) {
        showToast(result.error ?? 'The case could not be escalated.', 'error')
        return
      }
      showToast('Case escalated and managers notified.', 'success')
      await loadBoard()
      await loadDetail(activeCase.id)
    })
  }

  async function advance(step: SupportStep, approve: boolean) {
    if (!activeCase) return
    await withBusy(async () => {
      const result = await advanceSupportStage(activeCase.id, step.stage_key, approve)
      if (!result.ok) {
        showToast(result.error ?? 'The stage could not be completed.', 'error')
        return
      }
      if (result.data?.approval_required) {
        showToast(result.data.message ?? 'This stage needs a manager to approve it.', 'info')
        return
      }
      showToast(approve ? 'Stage approved and completed.' : 'Stage completed.', 'success')
      await loadBoard()
      await loadDetail(activeCase.id)
    })
  }

  async function reply(content: string, internal: boolean): Promise<boolean> {
    if (!activeCase || !staff) return false
    const result = await withBusy(() => sendSupportReply(
      activeCase.id,
      content,
      internal,
      { id: staff.id, name: staff.full_name ?? staff.name ?? 'Support' },
    ))
    if (!result?.ok) {
      showToast(result?.error ?? 'The reply could not be saved.', 'error')
      return false
    }
    showToast(internal ? 'Internal note saved.' : 'Reply sent.', 'success')
    await loadBoard()
    await loadDetail(activeCase.id)
    return true
  }

  async function generateSuggestions() {
    if (!activeCase) return
    setAiLoading(true)
    setAiError(null)
    const suggestions = await fetchSupportSuggestions(activeCase.id)
    if (!suggestions) {
      setAiError('Suggestions could not be generated. The support migration may not be applied yet.')
    } else {
      setDetail((current) => (current ? { ...current, suggestions } : current))
    }
    setAiLoading(false)
  }

  async function applySuggestion(suggestion: SupportSuggestion) {
    if (!activeCase) return
    if (
      isConsequentialSuggestion(suggestion.action?.type)
      && !window.confirm('This suggestion changes the case. Apply it and record your approval?')
    ) {
      return
    }
    await withBusy(async () => {
      const result = await applySupportSuggestion(suggestion.id)
      if (!result.ok) {
        showToast(result.error ?? 'The suggestion could not be applied.', 'error')
        return
      }
      if (result.data?.approval_required) {
        showToast(result.data.message ?? 'This suggestion needs a manager to approve it.', 'info')
        return
      }
      showToast('Suggestion applied and recorded.', 'success')
      await loadBoard()
      await loadDetail(activeCase.id)
    })
  }

  async function dismissSuggestion(suggestion: SupportSuggestion) {
    if (!activeCase) return
    await withBusy(async () => {
      const result = await dismissSupportSuggestion(suggestion.id)
      if (!result.ok) {
        showToast(result.error ?? 'The suggestion could not be dismissed.', 'error')
        return
      }
      showToast('Suggestion dismissed.', 'success')
      await loadDetail(activeCase.id)
    })
  }

  async function createTask() {
    if (!activeCase) return
    await withBusy(async () => {
      const result = await createSupportTask(activeCase.id)
      if (!result.ok) {
        showToast(result.error ?? 'The follow-up task could not be created.', 'error')
        return
      }
      showToast('Follow-up task created and linked.', 'success')
      await loadDetail(activeCase.id)
    })
  }

  async function rate(rating: number | null) {
    if (!activeCase) return
    const result = await setSupportSatisfaction(activeCase.id, rating)
    if (!result.ok) {
      showToast(result.error ?? 'The rating could not be saved.', 'error')
      return
    }
    showToast('Rating saved.', 'success')
    await loadDetail(activeCase.id)
  }

  async function createCase() {
    if (!businessId) return
    if (!form.subject.trim()) {
      showToast('A case subject is required.', 'error')
      return
    }
    setCreating(true)
    const input: CreateSupportCaseInput = {
      businessId,
      subject: form.subject.trim(),
      description: form.description.trim() || undefined,
      priority: form.priority,
      source: form.source,
      category: form.category || null,
      contactId: form.contactId || null,
      customerName: form.customerName.trim() || null,
      customerEmail: form.customerEmail.trim() || null,
      assigneeId: form.assigneeId || null,
    }
    const result = await createSupportCase(input)
    setCreating(false)
    if (!result.ok || !result.data) {
      showToast(result.error ?? 'The case could not be created.', 'error')
      return
    }
    showToast('Case created.', 'success')
    setShowNewCase(false)
    setForm(EMPTY_FORM)
    setContactQuery('')
    await loadBoard()
    selectCase((result.data as { id: string }).id)
  }

  if (!businessId) {
    return (
      <div className="p-6 text-sm text-[var(--av-text-secondary)]" role="status">
        Loading your workspace…
      </div>
    )
  }

  return (
    <EntitlementGate feature="support_tickets" modal={true}>
      <div className="space-y-4 pb-10" data-avenize-surface="support">
        <header className="flex flex-col gap-3 md:flex-row md:items-start md:justify-between">
          <div>
            <p className="inline-flex items-center gap-2 text-xs font-medium uppercase tracking-wide text-[var(--av-text-muted)]">
              <LifeBuoy size={14} aria-hidden="true" /> Support
            </p>
            <h1 className="mt-1 text-2xl font-semibold text-[var(--av-text)]">Support Command Centre</h1>
            <p className="mt-1 max-w-2xl text-sm text-[var(--av-text-secondary)]">
              Cases, the customer journey and support performance in one place. A case is the same record across every view — no duplicate ticket, no second customer.
            </p>
          </div>
          <div className="flex flex-wrap items-center gap-2">
            <SupportAppearanceMenu userId={userId} />
            <button
              type="button"
              onClick={() => { void loadBoard(); void loadConfig(); if (tab === 'insights') void loadInsights() }}
              className="inline-flex items-center gap-2 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-sm text-[var(--av-text)]"
            >
              <RefreshCw size={15} aria-hidden="true" /> Refresh
            </button>
            <button
              type="button"
              onClick={() => setShowNewCase(true)}
              className="inline-flex items-center gap-2 rounded-xl bg-[var(--av-primary)] px-4 py-2 text-sm font-medium text-white"
            >
              <Plus size={16} aria-hidden="true" /> New case
            </button>
          </div>
        </header>

        <nav aria-label="Support sections" className="flex gap-1 overflow-x-auto rounded-2xl bg-[var(--av-surface)] p-1 shadow-[var(--av-shadow-sm)]">
          {TABS.map((entry) => (
            <button
              key={entry.key}
              type="button"
              onClick={() => setTab(entry.key)}
              aria-current={tab === entry.key ? 'page' : undefined}
              className={`inline-flex items-center gap-2 whitespace-nowrap rounded-xl px-4 py-2 text-sm font-medium ${
                tab === entry.key
                  ? 'bg-[var(--av-primary)] text-white'
                  : 'text-[var(--av-text-secondary)] hover:bg-[var(--av-surface-2)]'
              }`}
            >
              {entry.key === 'settings' && <Settings2 size={14} aria-hidden="true" />}
              {entry.key === 'insights' && <Sparkles size={14} aria-hidden="true" />}
              {entry.label}
            </button>
          ))}
        </nav>

        {tab === 'cases' && (
          <div className="flex flex-col gap-4 lg:flex-row">
            <div className={`min-w-0 flex-1 ${selectedId ? 'hidden lg:block' : ''}`}>
              <CaseBoard
                board={board}
                loading={boardLoading}
                error={boardError}
                role={role}
                selectedId={selectedId}
                onRetry={() => void loadBoard()}
                onSelect={selectCase}
                onMove={(id, status) => void moveCase(id, status)}
                onNew={() => {
                  setForm({ ...EMPTY_FORM, priority: defaultPriority(config) })
                  setShowNewCase(true)
                }}
              />
            </div>
            {selectedId && (
              <div className="min-h-[70vh] w-full lg:w-[460px] lg:shrink-0">
                <CaseDetailPanel
                  detail={detailMatchesSelection ? detail : null}
                  loading={detailLoading || (detail !== null && !detailMatchesSelection)}
                  error={detailError}
                  role={role}
                  businessId={businessId}
                  staffOptions={staffOptions}
                  statuses={statuses}
                  priorities={priorities}
                  busy={busy}
                  aiLoading={aiLoading}
                  aiError={aiError}
                  onClose={() => selectCase(null)}
                  onRetry={() => selectedId && void loadDetail(selectedId)}
                  onStatus={(status) => void changeStatus(status)}
                  onAssign={(assignee) => void changeAssignee(assignee)}
                  onEscalate={(reason) => void escalate(reason)}
                  onReply={reply}
                  onAdvance={(step, approve) => void advance(step, approve)}
                  onSuggestionApply={(suggestion) => void applySuggestion(suggestion)}
                  onSuggestionDismiss={(suggestion) => void dismissSuggestion(suggestion)}
                  onGenerateSuggestions={() => void generateSuggestions()}
                  onCreateTask={() => void createTask()}
                  onSatisfaction={(rating) => void rate(rating)}
                />
              </div>
            )}
          </div>
        )}

        {tab === 'journey' && (
          <JourneyPanel
            businessId={businessId}
            config={config}
            cases={board?.cases ?? []}
            role={role}
            busy={busy}
            onRefresh={() => { void loadConfig(); void loadBoard() }}
            onError={(message) => showToast(message, 'error')}
          />
        )}

        {tab === 'insights' && (
          <SupportInsightsPanel
            insights={insights}
            loading={insightsLoading}
            error={insightsError}
            days={days}
            onDaysChange={setDays}
            onRetry={() => void loadInsights()}
          />
        )}

        {tab === 'settings' && (
          <SupportSettingsPanel
            businessId={businessId}
            config={config}
            role={role}
            busy={busy}
            onRefresh={() => { void loadConfig(); void loadBoard() }}
            onError={(message) => showToast(message, 'error')}
            onSuccess={(message) => showToast(message, 'success')}
          />
        )}

        {showNewCase && (
          <div className="fixed inset-0 z-50 flex items-end justify-center bg-black/40 p-0 sm:items-center sm:p-4" role="presentation">
            <div role="dialog" aria-modal="true" aria-label="Open a support case" className="max-h-[92dvh] w-full max-w-xl overflow-y-auto rounded-t-2xl bg-[var(--av-surface)] p-5 shadow-[var(--av-shadow-lg)] sm:rounded-2xl">
              <div className="flex items-start justify-between gap-3">
                <div>
                  <h2 className="text-lg font-semibold text-[var(--av-text)]">Open a case</h2>
                  <p className="text-sm text-[var(--av-text-secondary)]">The customer, owner and SLA clock are captured at creation.</p>
                </div>
                <button type="button" onClick={() => setShowNewCase(false)} className="rounded-lg p-1 text-[var(--av-text-muted)]" aria-label="Close">
                  <X size={18} aria-hidden="true" />
                </button>
              </div>

              <div className="mt-4 space-y-3">
                <label className="block text-xs text-[var(--av-text-muted)]">
                  Subject
                  <input value={form.subject} onChange={(event) => setForm({ ...form, subject: event.target.value })} className="mt-1 w-full rounded-xl border border-[var(--av-border)] px-3 py-2 text-sm" placeholder="What does the customer need?" />
                </label>
                <label className="block text-xs text-[var(--av-text-muted)]">
                  Description
                  <textarea value={form.description} onChange={(event) => setForm({ ...form, description: event.target.value })} rows={3} className="mt-1 w-full rounded-xl border border-[var(--av-border)] px-3 py-2 text-sm" placeholder="What happened, and what has been tried?" />
                </label>

                <div className="grid gap-3 sm:grid-cols-2">
                  <label className="block text-xs text-[var(--av-text-muted)]">
                    Priority
                    <select value={form.priority} onChange={(event) => setForm({ ...form, priority: event.target.value })} className="mt-1 w-full rounded-xl border border-[var(--av-border)] px-3 py-2 text-sm">
                      {priorities.map((priority) => <option key={priority.key} value={priority.key}>{priority.label}</option>)}
                    </select>
                  </label>
                  <label className="block text-xs text-[var(--av-text-muted)]">
                    Channel
                    <select value={form.source} onChange={(event) => setForm({ ...form, source: event.target.value })} className="mt-1 w-full rounded-xl border border-[var(--av-border)] px-3 py-2 text-sm">
                      {['in_app', 'email', 'chat', 'phone', 'social'].map((value) => <option key={value} value={value}>{value.replace('_', ' ')}</option>)}
                    </select>
                  </label>
                  <label className="block text-xs text-[var(--av-text-muted)]">
                    Owner
                    <select value={form.assigneeId} onChange={(event) => setForm({ ...form, assigneeId: event.target.value })} className="mt-1 w-full rounded-xl border border-[var(--av-border)] px-3 py-2 text-sm">
                      <option value="">Unassigned</option>
                      {staffOptions.map((member) => <option key={member.id} value={member.id}>{member.name}</option>)}
                    </select>
                  </label>
                  <label className="block text-xs text-[var(--av-text-muted)]">
                    Category
                    <input value={form.category} onChange={(event) => setForm({ ...form, category: event.target.value })} className="mt-1 w-full rounded-xl border border-[var(--av-border)] px-3 py-2 text-sm" placeholder="billing, bug, support…" />
                  </label>
                </div>

                <div className="rounded-xl border border-[var(--av-border)] p-3">
                  <p className="text-xs font-medium text-[var(--av-text-muted)]">Customer</p>
                  <input
                    value={contactQuery}
                    onChange={(event) => setContactQuery(event.target.value)}
                    placeholder="Search an existing contact"
                    className="mt-2 w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm"
                  />
                  {contactResults.length > 0 && (
                    <ul className="mt-2 divide-y divide-[var(--av-border)]">
                      {contactResults.map((contact) => (
                        <li key={contact.id}>
                          <button
                            type="button"
                            onClick={() => {
                              setForm({ ...form, contactId: contact.id, customerName: contact.name, customerEmail: contact.email ?? '' })
                              setContactQuery(contact.name)
                              setContactResults([])
                            }}
                            className="flex w-full items-center justify-between gap-2 py-2 text-left text-xs"
                          >
                            <span className="font-medium text-[var(--av-text)]">{contact.name}</span>
                            <span className="text-[var(--av-text-muted)]">{contact.email ?? contact.company ?? ''}</span>
                          </button>
                        </li>
                      ))}
                    </ul>
                  )}
                  <div className="mt-2 grid gap-2 sm:grid-cols-2">
                    <input value={form.customerName} onChange={(event) => setForm({ ...form, customerName: event.target.value })} placeholder="Customer name" className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" />
                    <input value={form.customerEmail} onChange={(event) => setForm({ ...form, customerEmail: event.target.value })} placeholder="Customer email" className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" />
                  </div>
                  <p className="mt-2 text-[11px] text-[var(--av-text-muted)]">
                    Selecting an existing contact keeps one customer identity instead of creating a duplicate.
                  </p>
                </div>
              </div>

              <div className="mt-4 flex justify-end gap-2">
                <button type="button" onClick={() => setShowNewCase(false)} className="rounded-xl border border-[var(--av-border)] px-4 py-2 text-sm">Cancel</button>
                <button type="button" onClick={() => void createCase()} disabled={creating} className="rounded-xl bg-[var(--av-primary)] px-4 py-2 text-sm font-medium text-white disabled:opacity-50">
                  {creating ? 'Opening…' : 'Open case'}
                </button>
              </div>
            </div>
          </div>
        )}
      </div>
    </EntitlementGate>
  )
}
