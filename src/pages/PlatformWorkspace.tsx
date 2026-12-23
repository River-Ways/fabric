import { useCallback, useEffect, useState } from 'react'
import {
  Activity,
  BarChart3,
  Clock,
  CreditCard,
  LifeBuoy,
  RefreshCw,
  ShieldCheck,
  Users,
} from 'lucide-react'
import { Link } from 'react-router-dom'
import { formatCurrency, formatDate, formatDateTime } from '../lib/format'
import { useToast } from '../components/Toast'
import {
  confirmPlanPayment,
  fetchAnalyticsOverview,
  fetchPaymentCloseout,
  fetchPendingPaymentRequests,
  fetchOperationsOverview,
  fetchPlatformWorkspace,
  fetchSecurityOverview,
  fetchSupportOverview,
  updatePlatformAssignment,
  type AnalyticsOverview,
  type PaymentCloseout,
  type PendingPaymentRequests,
  type OperationsOverview,
  type PlatformAssignment,
  type PlatformPanel,
  type PlatformWorkspace,
  type SecurityOverview,
  type SupportOverview,
} from '../lib/platformWorkforce'

// ============================================================================
// Delegated workspace — Stage 2, Workstream B
//
// A River Ways employee's own surface. Deliberately NOT the owner's console
// with fewer buttons: there is no console here, no platform-wide switch and no
// owner control. The panel list arrives from the server, derived from live
// grants, and every panel's data comes from an RPC that re-checks its scope.
// A revoked grant removes the panel on the next load.
// ============================================================================

const PANEL_ICON: Record<string, typeof Activity> = {
  workforce: Users,
  payments: CreditCard,
  support: LifeBuoy,
  operations: Activity,
  security: ShieldCheck,
  analytics: BarChart3,
  audit: ShieldCheck,
}

function Card({ title, children, aside }: { title: string; children: React.ReactNode; aside?: React.ReactNode }) {
  return (
    <section className="av-card p-5">
      <div className="mb-3 flex items-start justify-between gap-3">
        <h2 className="text-base font-semibold text-[var(--av-text)]">{title}</h2>
        {aside}
      </div>
      {children}
    </section>
  )
}

function Stat({ label, value, hint }: { label: string; value: React.ReactNode; hint?: string }) {
  return (
    <div className="rounded-[var(--av-radius-lg)] border border-[var(--av-border)] bg-[var(--av-surface-2)] p-4">
      <p className="text-xs uppercase tracking-wide text-[var(--av-text-muted)]">{label}</p>
      <p className="mt-1 text-2xl font-semibold text-[var(--av-text)]">{value}</p>
      {hint && <p className="mt-1 text-[11px] text-[var(--av-text-muted)]">{hint}</p>}
    </div>
  )
}

function Refused({ what }: { what: string }) {
  return (
    <p className="rounded-[var(--av-radius-md)] border border-[var(--av-border)] bg-[var(--av-surface-2)] p-4 text-sm text-[var(--av-text-muted)]">
      {what} is not available to your account. Access follows your grants, not your department or position.
    </p>
  )
}

const STATUS_LABEL: Record<string, string> = {
  assigned: 'Assigned',
  in_progress: 'In progress',
  blocked: 'Blocked',
  submitted: 'Submitted',
  approved: 'Approved',
  rejected: 'Sent back',
  cancelled: 'Cancelled',
  closed: 'Closed',
}

export default function PlatformWorkspace() {
  const { success, error: toastError } = useToast()
  const [workspace, setWorkspace] = useState<PlatformWorkspace | null>(null)
  const [loading, setLoading] = useState(true)
  const [busy, setBusy] = useState('')
  const [active, setActive] = useState<string>('work')

  const [operations, setOperations] = useState<OperationsOverview | null>(null)
  const [security, setSecurity] = useState<SecurityOverview | null>(null)
  const [analytics, setAnalytics] = useState<AnalyticsOverview | null>(null)
  const [support, setSupport] = useState<SupportOverview | null>(null)
  const [payments, setPayments] = useState<PendingPaymentRequests | null>(null)
  const [closeout, setCloseout] = useState<PaymentCloseout | null>(null)

  const load = useCallback(async () => {
    setLoading(true)
    try {
      const next = await fetchPlatformWorkspace()
      setWorkspace(next)
      if (next) {
        // Panels are fetched only for scopes the server already confirmed.
        const keys = next.panels.map(p => p.key)
        if (keys.includes('operations')) setOperations(await fetchOperationsOverview().catch(() => null))
        if (keys.includes('security')) setSecurity(await fetchSecurityOverview().catch(() => null))
        if (keys.includes('analytics')) setAnalytics(await fetchAnalyticsOverview().catch(() => null))
        if (keys.includes('support')) setSupport(await fetchSupportOverview().catch(() => null))
        if (keys.includes('payments')) {
          setPayments(await fetchPendingPaymentRequests().catch(() => null))
          setCloseout(await fetchPaymentCloseout(30).catch(() => null))
        }
      }
    } catch (e) {
      toastError(e instanceof Error ? e.message : 'Unable to load your workspace')
    } finally {
      setLoading(false)
    }
  }, [toastError])

  useEffect(() => { void load() }, [load])

  // Revalidate on return: a revocation that happened while this tab was open
  // must not leave a stale panel on screen.
  useEffect(() => {
    const onVisible = () => { if (document.visibilityState === 'visible') void load() }
    document.addEventListener('visibilitychange', onVisible)
    return () => document.removeEventListener('visibilitychange', onVisible)
  }, [load])

  const advance = async (a: PlatformAssignment, status: PlatformAssignment['status'], evidence?: string) => {
    setBusy(a.id)
    try {
      await updatePlatformAssignment({ assignmentId: a.id, status, evidence: evidence ?? null })
      success(`Marked ${STATUS_LABEL[status] ?? status}.`)
      await load()
    } catch (e) {
      toastError(e instanceof Error ? e.message : 'That change was refused')
    } finally {
      setBusy('')
    }
  }

  if (loading && !workspace) {
    return (
      <div className="av-backdrop min-h-screen px-4 py-10">
        <div className="mx-auto max-w-5xl text-sm text-[var(--av-text-muted)]">Loading your workspace…</div>
      </div>
    )
  }

  if (!workspace) {
    return (
      <div className="av-backdrop min-h-screen px-4 py-10">
        <div className="mx-auto max-w-xl av-card p-8 text-center">
          <ShieldCheck className="mx-auto text-[var(--av-text-muted)]" size={32} />
          <h1 className="mt-4 text-lg font-semibold text-[var(--av-text)]">No delegated access</h1>
          <p className="mt-2 text-sm leading-6 text-[var(--av-text-muted)]">
            This workspace is for River Ways employees holding an active platform grant. If that should be you,
            ask the platform owner to grant a scope — employment alone does not open it.
          </p>
          <div className="mt-5 flex flex-wrap justify-center gap-3">
            <button onClick={() => void load()} className="inline-flex items-center gap-2 rounded-[var(--av-radius-md)] border border-[var(--av-border)] px-4 py-2 text-sm text-[var(--av-text)]">
              <RefreshCw size={15} /> Re-check
            </button>
            <Link to="/app" className="inline-flex items-center rounded-[var(--av-radius-md)] bg-[var(--av-primary)] px-4 py-2 text-sm font-medium text-white">
              Back to my work
            </Link>
          </div>
        </div>
      </div>
    )
  }

  const tabs = [
    { key: 'work', label: 'My work', icon: Clock },
    ...workspace.panels.map((p: PlatformPanel) => ({ key: p.key, label: p.label, icon: PANEL_ICON[p.key] ?? Activity })),
  ]

  const openAssignments = workspace.my_assignments

  return (
    <div className="av-backdrop min-h-screen">
      <header className="border-b border-[var(--av-border)] bg-[var(--av-surface)]/80 px-4 py-5 backdrop-blur">
        <div className="mx-auto max-w-6xl">
          <div className="flex flex-wrap items-start justify-between gap-4">
            <div>
              <p className="text-xs uppercase tracking-[0.18em] text-[var(--av-text-muted)]">River Ways</p>
              <h1 className="mt-1 text-xl font-semibold text-[var(--av-text)]">
                {workspace.me.full_name || workspace.me.work_email}
              </h1>
              <p className="mt-1 text-sm text-[var(--av-text-muted)]">
                {workspace.me.position ?? 'Delegated operator'}
                {workspace.me.department_name ? ` · ${workspace.me.department_name}` : ''}
                {workspace.heads_departments.length > 0
                  ? ` · head of ${workspace.heads_departments.map(d => d.name).join(', ')}`
                  : ''}
              </p>
            </div>
            <div className="flex items-center gap-2">
              {workspace.counts.my_overdue > 0 && (
                <span className="rounded-full bg-[var(--av-danger-soft)] px-3 py-1 text-xs font-medium text-[var(--av-danger)]">
                  {workspace.counts.my_overdue} overdue
                </span>
              )}
              <button onClick={() => void load()} className="inline-flex items-center gap-2 rounded-[var(--av-radius-md)] border border-[var(--av-border)] px-3 py-2 text-sm text-[var(--av-text)]">
                <RefreshCw size={14} /> Refresh
              </button>
              {workspace.is_owner && (
                <Link to="/platform-ops" className="rounded-[var(--av-radius-md)] bg-[var(--av-primary)] px-3 py-2 text-sm font-medium text-white">
                  Owner console
                </Link>
              )}
            </div>
          </div>

          <div className="mt-4 flex flex-wrap gap-1.5">
            {workspace.scopes.map(s => (
              <span key={s.grant_id} className="rounded-full border border-[var(--av-border)] bg-[var(--av-surface-2)] px-2.5 py-1 text-[11px] text-[var(--av-text)]">
                {s.scope_key}
                {s.expires_at ? ` · until ${formatDate(s.expires_at)}` : ''}
              </span>
            ))}
            {workspace.scopes.length === 0 && (
              <span className="text-[11px] text-[var(--av-text-muted)]">No active grants</span>
            )}
          </div>
        </div>
      </header>

      <nav className="border-b border-[var(--av-border)] bg-[var(--av-surface)]/60 px-4">
        <div className="mx-auto flex max-w-6xl gap-1 overflow-x-auto py-2">
          {tabs.map(({ key, label, icon: Icon }) => (
            <button
              key={key}
              onClick={() => setActive(key)}
              className={`flex shrink-0 items-center gap-2 rounded-[var(--av-radius-md)] px-3 py-2 text-sm ${
                active === key
                  ? 'bg-[var(--av-primary-soft)] font-medium text-[var(--av-primary)]'
                  : 'text-[var(--av-text-muted)] hover:bg-[var(--av-surface-2)]'
              }`}
            >
              <Icon size={15} /> {label}
            </button>
          ))}
        </div>
      </nav>

      <main className="mx-auto max-w-6xl space-y-5 px-4 py-6">
        {active === 'work' && (
          <>
            <div className="grid gap-3 sm:grid-cols-3">
              <Stat label="Open work" value={workspace.counts.my_open} />
              <Stat label="Overdue" value={workspace.counts.my_overdue} />
              <Stat label="Awaiting my approval" value={workspace.counts.awaiting_my_approval} />
            </div>

            <Card title="Assigned to me">
              {openAssignments.length === 0 ? (
                <p className="text-sm text-[var(--av-text-muted)]">Nothing is assigned to you right now.</p>
              ) : (
                <ul className="divide-y divide-[var(--av-border)]">
                  {openAssignments.map(a => (
                    <li key={a.id} className="py-3">
                      <div className="flex flex-wrap items-start justify-between gap-3">
                        <div className="min-w-0">
                          <p className="text-sm font-medium text-[var(--av-text)]">{a.title}</p>
                          <p className="mt-0.5 text-xs text-[var(--av-text-muted)]">
                            {STATUS_LABEL[a.status] ?? a.status} · {a.priority} priority
                            {a.due_at ? ` · due ${formatDate(a.due_at)}` : ''}
                            {a.department_key ? ` · ${a.department_key}` : ''}
                          </p>
                          {a.completion_criteria && (
                            <p className="mt-1 text-xs text-[var(--av-text-muted)]">Done when: {a.completion_criteria}</p>
                          )}
                          {a.required_scope && a.can_act === false && (
                            <p className="mt-1 text-xs font-medium text-[var(--av-danger)]">
                              This work needs <code>{a.required_scope}</code>, which you do not hold. You can see it
                              and comment on it, but you cannot act on the underlying operation.
                            </p>
                          )}
                          {a.blocker_reason && (
                            <p className="mt-1 text-xs text-[var(--av-warning)]">Blocked: {a.blocker_reason}</p>
                          )}
                        </div>
                        <div className="flex flex-wrap gap-1.5">
                          {a.status === 'assigned' && (
                            <button disabled={busy === a.id} onClick={() => void advance(a, 'in_progress')}
                              className="rounded-[var(--av-radius-sm)] border border-[var(--av-border)] px-2.5 py-1 text-[11px] text-[var(--av-text)] disabled:opacity-50">
                              Start
                            </button>
                          )}
                          {a.status === 'in_progress' && (
                            <>
                              <button disabled={busy === a.id} onClick={() => {
                                const why = window.prompt('What is blocking this?')
                                if (!why) return
                                void (async () => {
                                  setBusy(a.id)
                                  try {
                                    await updatePlatformAssignment({ assignmentId: a.id, status: 'blocked', blockerReason: why })
                                    success('Marked blocked.')
                                    await load()
                                  } catch (e) {
                                    toastError(e instanceof Error ? e.message : 'That change was refused')
                                  } finally { setBusy('') }
                                })()
                              }}
                                className="rounded-[var(--av-radius-sm)] border border-[var(--av-border)] px-2.5 py-1 text-[11px] text-[var(--av-warning)] disabled:opacity-50">
                                Block
                              </button>
                              <button disabled={busy === a.id} onClick={() => {
                                const note = window.prompt('What are you submitting as evidence?') ?? ''
                                void advance(a, 'submitted', note)
                              }}
                                className="rounded-[var(--av-radius-sm)] bg-[var(--av-primary)] px-2.5 py-1 text-[11px] font-medium text-white disabled:opacity-50">
                                Submit
                              </button>
                            </>
                          )}
                          {a.status === 'blocked' && (
                            <button disabled={busy === a.id} onClick={() => void advance(a, 'in_progress')}
                              className="rounded-[var(--av-radius-sm)] border border-[var(--av-border)] px-2.5 py-1 text-[11px] text-[var(--av-text)] disabled:opacity-50">
                              Resume
                            </button>
                          )}
                          {a.status === 'rejected' && (
                            <button disabled={busy === a.id} onClick={() => void advance(a, 'assigned')}
                              className="rounded-[var(--av-radius-sm)] border border-[var(--av-border)] px-2.5 py-1 text-[11px] text-[var(--av-text)] disabled:opacity-50">
                              Pick back up
                            </button>
                          )}
                        </div>
                      </div>
                      {a.evidence && <p className="mt-1 text-xs text-[var(--av-text-muted)]">Evidence: {a.evidence}</p>}
                    </li>
                  ))}
                </ul>
              )}
            </Card>

            {workspace.department_work.length > 0 && (
              <Card
                title="My department"
                aside={<span className="text-xs text-[var(--av-text-muted)]">visible because you head it — this is not a grant</span>}
              >
                <ul className="divide-y divide-[var(--av-border)]">
                  {workspace.department_work.map(w => (
                    <li key={w.id} className="flex flex-wrap items-center justify-between gap-2 py-2 text-sm">
                      <span className="text-[var(--av-text)]">{w.title}</span>
                      <span className="text-xs text-[var(--av-text-muted)]">
                        {w.assignee_email ?? 'unassigned'} · {STATUS_LABEL[w.status] ?? w.status}
                        {w.due_at ? ` · due ${formatDate(w.due_at)}` : ''}
                      </span>
                    </li>
                  ))}
                </ul>
              </Card>
            )}
          </>
        )}

        {active === 'operations' && (
          <Card title="Operations">
            {!operations ? <Refused what="The operations panel" /> : (
              <>
                <div className="grid gap-3 sm:grid-cols-3">
                  <Stat label="Open incidents" value={operations.incidents_open.length} />
                  <Stat label="Failures (24h)" value={operations.background_failures_24h} />
                  <Stat label="Resolved (7d)" value={operations.incidents_resolved_7d} />
                </div>
                <ul className="mt-4 divide-y divide-[var(--av-border)]">
                  {operations.incidents_open.length === 0 && (
                    <li className="py-2 text-sm text-[var(--av-text-muted)]">No open incidents.</li>
                  )}
                  {operations.incidents_open.map(i => (
                    <li key={i.id} className="py-2">
                      <p className="text-sm text-[var(--av-text)]">{i.title}</p>
                      <p className="text-xs text-[var(--av-text-muted)]">
                        {i.severity} · {i.status} · opened {formatDateTime(i.opened_at)}
                        {i.affected_business_count ? ` · ${i.affected_business_count} businesses affected` : ''}
                      </p>
                    </li>
                  ))}
                </ul>
                <ul className="mt-4 grid gap-2 sm:grid-cols-2">
                  {operations.integrations.map(i => (
                    <li key={i.integration} className="flex items-center justify-between rounded-[var(--av-radius-md)] border border-[var(--av-border)] px-3 py-2 text-sm">
                      <span className="text-[var(--av-text)]">{i.display_name}</span>
                      <span className={i.status === 'healthy' ? 'text-[var(--av-success)]' : i.status === 'down' ? 'text-[var(--av-danger)]' : 'text-[var(--av-warning)]'}>
                        {i.status}
                      </span>
                    </li>
                  ))}
                </ul>
                {!operations.can_write && (
                  <p className="mt-4 text-xs text-[var(--av-text-muted)]">
                    Read-only: acknowledging or resolving an incident needs <code>ops.incident.write</code>.
                  </p>
                )}
              </>
            )}
          </Card>
        )}

        {active === 'security' && (
          <Card title="Security">
            {!security ? <Refused what="The security panel" /> : (
              <>
                <div className="grid gap-3 sm:grid-cols-3">
                  <Stat label="Failed sign-ins (7d)" value={security.failed_signins_7d} />
                  <Stat label="Suspended employees" value={security.employees_suspended} />
                  <Stat label="Grants without expiry" value={security.grants_without_expiry} hint="review candidates" />
                </div>
                <h3 className="mt-5 text-xs uppercase tracking-wide text-[var(--av-text-muted)]">Refused platform actions (7d)</h3>
                {security.denied_platform_actions_7d.length === 0 ? (
                  <p className="mt-1 text-sm text-[var(--av-text-muted)]">No refusals recorded.</p>
                ) : (
                  <ul className="mt-1 divide-y divide-[var(--av-border)] text-sm">
                    {security.denied_platform_actions_7d.map(d => (
                      <li key={`${d.action}-${d.scope}`} className="flex justify-between py-1.5">
                        <span className="text-[var(--av-text)]">{d.action}</span>
                        <span className="text-xs text-[var(--av-text-muted)]">{d.scope ?? 'unknown scope'} · {d.total}</span>
                      </li>
                    ))}
                  </ul>
                )}
                <h3 className="mt-5 text-xs uppercase tracking-wide text-[var(--av-text-muted)]">Grants expiring within 30 days</h3>
                {security.grants_expiring_30d.length === 0 ? (
                  <p className="mt-1 text-sm text-[var(--av-text-muted)]">None.</p>
                ) : (
                  <ul className="mt-1 divide-y divide-[var(--av-border)] text-sm">
                    {security.grants_expiring_30d.map(g => (
                      <li key={`${g.employee_email}-${g.scope_key}`} className="flex justify-between py-1.5">
                        <span className="text-[var(--av-text)]">{g.employee_email}</span>
                        <span className="text-xs text-[var(--av-warning)]">{g.scope_key} · {formatDate(g.expires_at)}</span>
                      </li>
                    ))}
                  </ul>
                )}
              </>
            )}
          </Card>
        )}

        {active === 'analytics' && (
          <Card title="Adoption and performance">
            {!analytics ? <Refused what="The analytics panel" /> : (
              <>
                <div className="grid gap-3 sm:grid-cols-4">
                  <Stat label="Businesses" value={analytics.businesses_total} hint={`+${analytics.businesses_new_30d} in 30d`} />
                  <Stat label="Active staff" value={analytics.staff_active} />
                  <Stat label="Accounts" value={analytics.accounts_total} hint={`+${analytics.accounts_new_30d} in 30d`} />
                  <Stat label="Plans tracked" value={analytics.plan_mix.length} />
                </div>
                <h3 className="mt-5 text-xs uppercase tracking-wide text-[var(--av-text-muted)]">Module adoption (30d, counted from real usage)</h3>
                {analytics.module_adoption_30d.length === 0 ? (
                  <p className="mt-1 text-sm text-[var(--av-text-muted)]">No usage recorded in the window.</p>
                ) : (
                  <ul className="mt-1 divide-y divide-[var(--av-border)] text-sm">
                    {analytics.module_adoption_30d.map(m => (
                      <li key={m.module_key} className="flex justify-between py-1.5">
                        <span className="text-[var(--av-text)]">{m.module_key}</span>
                        <span className="text-xs text-[var(--av-text-muted)]">{m.events} events · {m.businesses} businesses</span>
                      </li>
                    ))}
                  </ul>
                )}
              </>
            )}
          </Card>
        )}

        {active === 'support' && (
          <Card title="Support">
            {!support ? <Refused what="The support panel" /> : (
              <>
                <div className="grid gap-3 sm:grid-cols-3">
                  <Stat label="Unconfirmed (30d)" value={support.unconfirmed_30d} />
                  <Stat label="Accounts without a business" value={support.accounts_without_business} />
                  <Stat label="Accounts shown" value={support.accounts.length} />
                </div>
                <ul className="mt-4 divide-y divide-[var(--av-border)] text-sm">
                  {support.accounts.map(a => (
                    <li key={a.user_id} className="flex flex-wrap items-center justify-between gap-2 py-2">
                      <span className="text-[var(--av-text)]">{a.email ?? a.user_id}</span>
                      <span className="text-xs text-[var(--av-text-muted)]">
                        {a.business_name ?? 'no business'} · {a.account_type ?? 'unclassified'}
                        {a.email_confirmed ? '' : ' · unconfirmed'}
                      </span>
                    </li>
                  ))}
                </ul>
                {!support.can_write && (
                  <p className="mt-4 text-xs text-[var(--av-text-muted)]">
                    Read-only: changing an account classification needs <code>support.accounts.write</code>.
                  </p>
                )}
              </>
            )}
          </Card>
        )}

        {active === 'payments' && (
          <Card title="Payments">
            {!payments ? <Refused what="The payments panel" /> : (
              <>
                <h3 className="text-xs uppercase tracking-wide text-[var(--av-text-muted)]">Awaiting confirmation</h3>
                {payments.requests.length === 0 ? (
                  <p className="mt-1 text-sm text-[var(--av-text-muted)]">No payment requests are waiting.</p>
                ) : (
                  <ul className="mt-1 divide-y divide-[var(--av-border)] text-sm">
                    {payments.requests.map(r => (
                      <li key={r.reference} className="flex flex-wrap items-center justify-between gap-2 py-2">
                        <div className="min-w-0">
                          <p className="text-[var(--av-text)]">{r.business_name}</p>
                          <p className="text-xs text-[var(--av-text-muted)]">
                            {r.reference} · {r.plan_code}/{r.billing_cycle} · {formatCurrency(r.amount_cents / 100, r.currency)}
                            · requested {formatDate(r.created_at)}
                          </p>
                        </div>
                        {payments.authorized && (
                          <button
                            disabled={busy === r.reference}
                            onClick={() => {
                              setBusy(r.reference)
                              void (async () => {
                                try {
                                  const res = await confirmPlanPayment(r.reference)
                                  if (res.ok) success('Payment confirmed and recorded against the subscription.')
                                  else toastError(res.error ?? 'The payment could not be confirmed')
                                  await load()
                                } catch (e) {
                                  toastError(e instanceof Error ? e.message : 'The confirmation was refused')
                                } finally { setBusy('') }
                              })()
                            }}
                            className="rounded-[var(--av-radius-sm)] bg-[var(--av-primary)] px-2.5 py-1 text-[11px] font-medium text-white disabled:opacity-50">
                            Confirm
                          </button>
                        )}
                      </li>
                    ))}
                  </ul>
                )}

                <h3 className="mt-5 text-xs uppercase tracking-wide text-[var(--av-text-muted)]">Reconciliation, last 30 days</h3>
                {!closeout ? (
                  <p className="mt-1 text-sm text-[var(--av-text-muted)]">
                    The closeout report is not available to your account.
                  </p>
                ) : (
                  <div className="mt-1 grid gap-3 sm:grid-cols-2">
                    {Object.entries(closeout.buckets).slice(0, 6).map(([key, v]) => (
                      <div key={key} className="rounded-[var(--av-radius-md)] border border-[var(--av-border)] bg-[var(--av-surface-2)] p-3">
                        <p className="text-xs text-[var(--av-text-muted)]">{key.replaceAll('_', ' ')}</p>
                        <p className="mt-1 text-sm text-[var(--av-text)]">
                          {v.count ?? 0} records{v.value ? ` · ${formatCurrency(v.value)}` : ''}
                        </p>
                      </div>
                    ))}
                  </div>
                )}
                <p className="mt-4 text-xs text-[var(--av-text-muted)]">
                  Refunds are not part of this stage: confirming a settled payment is a different authority from
                  moving money back.
                </p>
              </>
            )}
          </Card>
        )}

        {['workforce', 'audit'].includes(active) && (
          <Card title={tabs.find(t => t.key === active)?.label ?? active}>
            <p className="text-sm text-[var(--av-text-muted)]">
              {active === 'workforce' && 'Workforce management is available inside the owner console. Open it from the button above.'}
              {active === 'audit' && 'The platform audit trail is readable in the owner console until this panel is brought across.'}
            </p>
          </Card>
        )}
      </main>
    </div>
  )
}
