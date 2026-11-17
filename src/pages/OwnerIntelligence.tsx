import { formatDate, formatDateTime, formatNumber } from '../lib/format'
// Owner-Only Business Intelligence — checklist #18.
// A private intelligence layer ordinary users cannot access. Owner/admin-gated
// at THREE layers (defense-in-depth): (1) client role check here (UX only),
// (2) the owner_intelligence RPC verifies role IN ('owner','admin') AND business
// membership via get_current_staff (the real boundary — SECURITY DEFINER bypasses
// RLS so the RPC guard is the security control), (3) RLS on usage_events.
//
// #21 boundary: surfaces ONLY operational/usage data (usage_events + automations).
// NEVER legal_cases, disciplinary, board finance, or litigation — those live
// behind separate walled policies and are excluded from this layer by design.
// The RPC declares data_scope = 'operational_and_usage_only'.

import { useState, useEffect } from 'react'
import { useAuth } from '../lib/AuthContext'
import { fetchOwnerIntelligence, fetchSectorBenchmark, fetchAutomationHealth, fetchAutomationDLQHealth, fetchCostGovernor, reviveDeadLetteredAutomation, type OwnerIntelligence, type SectorBenchmark, type AutomationHealth, type AutomationDLQHealth, type CostGovernorPayload } from '../lib/businessOS'
import { marginStatus, marginStatusLabel, usageFraction, formatCents, overageLabel, type LedgerMonth } from '../lib/costGovernor'
import { ClaimTag, ClaimNote } from '../components/Evidence'
import {
  ShieldCheck, ShieldAlert, Loader2, Activity, Zap, AlertTriangle,
  BarChart3, TrendingDown, Settings2, Lock, CheckCircle2, XCircle, Globe,
  Inbox, RotateCcw,
} from 'lucide-react'

function useIsOwnerAdmin() {
  const { staff } = useAuth()
  return staff?.role === 'owner' || staff?.role === 'admin'
}

const REUSE_COLORS: Record<string, string> = {
  reused: 'text-[var(--av-success)] bg-[var(--av-success-soft)]',
  returning: 'text-[var(--av-primary)] bg-[var(--av-primary-soft)]',
  activated: 'text-[var(--av-warning)] bg-[var(--av-warning-soft)]',
  view_only: 'text-[var(--av-text-secondary)] bg-[var(--av-surface-2)]',
}

export default function OwnerIntelligence() {
  const isOwnerAdmin = useIsOwnerAdmin()
  const { staff } = useAuth()
  const bid = staff?.business_id
  const [data, setData] = useState<OwnerIntelligence | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [benchmark, setBenchmark] = useState<SectorBenchmark | null>(null)
  const [health, setHealth] = useState<AutomationHealth | null>(null)
  const [dlq, setDlq] = useState<AutomationDLQHealth | null>(null)
  const [cost, setCost] = useState<CostGovernorPayload | null>(null)

  useEffect(() => {
    if (!bid || !isOwnerAdmin) {
      setLoading(false)
      return
    }
    let active = true
    ;(async () => {
      try {
        const result = await fetchOwnerIntelligence(bid)
        if (!active) return
        setData(result)
      } catch (e: any) {
        // Non-blocking (§24): the RPC may not be deployed, or a transient
        // error. Surface honestly but never crash.
        console.error('owner_intelligence failed (non-blocking):', e)
        if (/could not find the function|PGRST202/i.test(e?.message || '')) {
          setError('Intelligence analytics are not yet configured on this deployment.')
        } else {
          setError('Could not load intelligence analytics. Please try again.')
        }
      } finally {
        if (active) setLoading(false)
      }
      // #16 sector benchmark (best-effort, non-blocking).
      try {
        const sb = await fetchSectorBenchmark(bid)
        if (active) setBenchmark(sb)
      } catch (e) {
        console.error('sector_benchmark failed (non-blocking):', e)
      }
      // #20 automation health (best-effort, non-blocking).
      try {
        const ah = await fetchAutomationHealth(bid)
        if (active) setHealth(ah)
      } catch (e) {
        console.error('automation_health failed (non-blocking):', e)
      }
      // §N automation dead-letter queue health (best-effort, non-blocking).
      fetchAutomationDLQHealth(bid).then(d => { if (active) setDlq(d) })
        .catch(() => { /* migration not deployed — non-blocking */ })
      // C15/C16 cost governor + ledger (best-effort, non-blocking).
      fetchCostGovernor(bid).then(c => { if (active) setCost(c) })
        .catch(() => { /* migration not deployed — non-blocking */ })
    })()
    return () => { active = false }
  }, [bid, isOwnerAdmin])

  // Layer 1 (UX gate): non-owners never see the analytics. The RPC is the
  // real boundary (layer 2), so even a direct URL or a tampered client
  // cannot read another business's intelligence.
  if (!isOwnerAdmin) {
    return (
      <div className="max-w-3xl mx-auto px-4 py-12">
        <div className="flex items-center gap-3 mb-4">
          <Lock className="w-6 h-6 text-[var(--av-warning)]" />
          <h1 className="text-xl font-semibold text-[var(--av-text)]">Owner Intelligence</h1>
        </div>
        <div className="rounded-xl border border-[var(--av-warning)]/30 bg-[var(--av-warning-soft)] p-6">
          <ShieldAlert className="w-8 h-8 text-[var(--av-warning)] mb-3" />
          <p className="text-sm text-amber-800">
            This area is restricted to business owners and admins. The analytics here
            cover how your team uses Avenize, which modules are adopted or abandoned,
            and where workflows stall. Access is verified server-side.
          </p>
        </div>
      </div>
    )
  }

  if (loading) {
    return (
      <div className="flex items-center justify-center py-20">
        <Loader2 className="w-6 h-6 animate-spin text-[var(--av-text-muted)]" />
      </div>
    )
  }

  if (error || !data) {
    return (
      <div className="max-w-3xl mx-auto px-4 py-12">
        <h1 className="text-xl font-semibold text-[var(--av-text)] mb-4">Owner Intelligence</h1>
        <div className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-2)] p-6">
          <p className="text-sm text-[var(--av-text-secondary)]">{error || 'No intelligence data available yet.'}</p>
          <ClaimNote tone="muted">As your team uses Avenize, analytics will populate here automatically.</ClaimNote>
        </div>
      </div>
    )
  }

  const fa = data.feature_activation || []
  const qt = data.quick_turnoff || []
  const ia = data.ignored_automations || []
  const wf = data.workflow_funnel || []
  const oc = data.onboarding_completion

  return (
    <div className="max-w-6xl mx-auto px-4 py-8 space-y-8">
      {/* Header */}
      <div className="flex items-start justify-between gap-4 flex-wrap">
        <div>
          <h1 className="text-2xl font-semibold text-[var(--av-text)] flex items-center gap-2">
            <ShieldCheck className="w-6 h-6 text-[var(--av-primary)]" />
            Owner Intelligence
          </h1>
          <p className="text-sm text-[var(--av-text-muted)] mt-1">
            How your team actually uses Avenize — adoption, abandonment, and workflow health.
          </p>
        </div>
        <ClaimTag type="FACT" />
      </div>

      {/* #21 boundary declaration */}
      <div className="rounded-lg border border-blue-100 bg-[var(--av-primary-soft)] p-3 flex items-start gap-2">
        <Lock className="w-4 h-4 text-[var(--av-primary)] mt-0.5 shrink-0" />
        <p className="text-xs text-[var(--av-primary)]800">
          <strong>Data scope:</strong> operational and usage data only. This view never surfaces
          privileged or walled content (legal, disciplinary, board finance, litigation). Access is
          verified server-side — ordinary staff cannot reach this data.
        </p>
      </div>

      {/* Onboarding completion */}
      {oc && (
        <section className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-5 shadow-sm">
          <h2 className="text-sm font-semibold text-[var(--av-text)] mb-3 flex items-center gap-2">
            <CheckCircle2 className="w-4 h-4 text-[var(--av-success)]" />
            Onboarding Completion
          </h2>
          <div className="grid grid-cols-3 gap-4 text-sm">
            <div>
              <div className="text-xs text-[var(--av-text-muted)]">Completed</div>
              <div className="font-medium text-[var(--av-text)]">{formatDate(oc.completed_at)}</div>
            </div>
            <div>
              <div className="text-xs text-[var(--av-text-muted)]">Steps reached</div>
              <div className="font-medium text-[var(--av-text)]">{oc.steps_reached} / 5</div>
            </div>
            <div>
              <div className="text-xs text-[var(--av-text-muted)]">Duration</div>
              <div className="font-medium text-[var(--av-text)]">{Math.round(oc.duration_seconds / 60)} min</div>
            </div>
          </div>
        </section>
      )}

      {/* Feature activation + reuse */}
      <section className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-5 shadow-sm">
        <h2 className="text-sm font-semibold text-[var(--av-text)] mb-3 flex items-center gap-2">
          <Activity className="w-4 h-4 text-[var(--av-primary)]" />
          Feature Adoption & Reuse
        </h2>
        {fa.length === 0 ? (
          <ClaimNote tone="muted">No feature usage recorded yet. As your team creates, updates, or activates items, modules will appear here with their adoption status.</ClaimNote>
        ) : (
          <div className="space-y-2">
            {fa.map((f) => (
              <div key={f.module_key} className="flex items-center justify-between py-2 border-b border-[var(--av-border)] last:border-0">
                <div>
                  <div className="text-sm font-medium text-[var(--av-text)] capitalize">{f.module_key.replace(/_/g, ' ')}</div>
                  <div className="text-xs text-[var(--av-text-muted)]">
                    {f.first_active_at ? `First active ${formatDate(f.first_active_at)}` : 'Viewed but not yet used'}
                    {f.last_active_at && ` · last ${formatDate(f.last_active_at)}`}
                  </div>
                </div>
                <div className="flex items-center gap-3">
                  <span className="text-xs text-[var(--av-text-muted)]">{f.distinct_active_days}d active</span>
                  <span className={`text-xs font-medium px-2 py-1 rounded-full ${REUSE_COLORS[f.reuse_label] || REUSE_COLORS.view_only}`}>
                    {f.reuse_label.replace(/_/g, ' ')}
                  </span>
                </div>
              </div>
            ))}
          </div>
        )}
        <ClaimNote tone="muted">"view_only" = a module was opened but never used to create/edit. "activated" = used once. "returning" = 2–4 distinct days. "reused" = 5+ days — genuine adoption.</ClaimNote>
      </section>

      {/* Quick turnoff — modules switched off quickly */}
      <section className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-5 shadow-sm">
        <h2 className="text-sm font-semibold text-[var(--av-text)] mb-3 flex items-center gap-2">
          <TrendingDown className="w-4 h-4 text-[var(--av-warning)]" />
          Modules Switched Off Quickly
          <ClaimTag type="INFERENCE" />
        </h2>
        <p className="text-xs text-[var(--av-text-muted)] mb-3">Tools selected then deselected within 7 days — a signal of mismatched expectations at setup.</p>
        {qt.length === 0 ? (
          <ClaimNote tone="muted">No tools were switched off quickly. Good sign — your team's initial selections are sticking.</ClaimNote>
        ) : (
          <div className="space-y-2">
            {qt.map((t, i) => (
              <div key={i} className="flex items-center justify-between py-2 border-b border-[var(--av-border)] last:border-0">
                <div className="text-sm font-medium text-[var(--av-text)] capitalize">{t.tool_key.replace(/_/g, ' ')}</div>
                <div className="text-xs text-[var(--av-text-muted)]">
                  Selected {formatDate(t.selected_at)} → off in {t.days_until_turnoff}d
                </div>
              </div>
            ))}
          </div>
        )}
      </section>

      {/* Ignored automations */}
      <section className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-5 shadow-sm">
        <h2 className="text-sm font-semibold text-[var(--av-text)] mb-3 flex items-center gap-2">
          <Zap className="w-4 h-4 text-[var(--av-text)]" />
          Ignored Automations
        </h2>
        <p className="text-xs text-[var(--av-text-muted)] mb-3">Automations created but never (or rarely) triggered — candidates for cleanup or reconfiguration.</p>
        {ia.length === 0 ? (
          <ClaimNote tone="muted">No automations recorded. When you create automations, those that never fire will surface here.</ClaimNote>
        ) : (
          <div className="space-y-2">
            {ia.map((a) => {
              const ignored = a.run_count === 0 && a.enabled
              return (
                <div key={a.id} className="flex items-center justify-between py-2 border-b border-[var(--av-border)] last:border-0">
                  <div className="flex items-center gap-2">
                    {ignored ? <XCircle className="w-4 h-4 text-[var(--av-danger)]" /> : <CheckCircle2 className="w-4 h-4 text-[var(--av-success)]" />}
                    <div>
                      <div className="text-sm font-medium text-[var(--av-text)]">{a.name}</div>
                      <div className="text-xs text-[var(--av-text-muted)]">{a.trigger_type} · created {formatDate(a.created_at)}</div>
                    </div>
                  </div>
                  <div className="text-right">
                    <div className="text-sm font-medium text-[var(--av-text)]">{a.run_count} runs</div>
                    <div className="text-xs text-[var(--av-text-muted)]">{a.enabled ? 'enabled' : 'disabled'}</div>
                  </div>
                </div>
              )
            })}
          </div>
        )}
      </section>

      {/* #20 Automation health — success/failure rates + recent runs */}
      {health && health.authorized && (
        <section className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-5 shadow-sm">
          <h2 className="text-sm font-semibold text-[var(--av-text)] mb-3 flex items-center gap-2">
            <Activity className="w-4 h-4 text-[var(--av-primary)]" />
            Automation Health
          </h2>
          <div className="grid grid-cols-2 md:grid-cols-4 gap-4 mb-4">
            <div>
              <div className="text-xs text-[var(--av-text-muted)]">Total automations</div>
              <div className="text-lg font-semibold text-[var(--av-text)]">{health.total_automations}</div>
            </div>
            <div>
              <div className="text-xs text-[var(--av-text-muted)]">Enabled</div>
              <div className="text-lg font-semibold text-[var(--av-text)]">{health.enabled_automations}</div>
            </div>
            <div>
              <div className="text-xs text-[var(--av-text-muted)]">Successful runs</div>
              <div className="text-lg font-semibold text-[var(--av-success)]">{health.successful_runs}</div>
            </div>
            <div>
              <div className="text-xs text-[var(--av-text-muted)]">Failed runs</div>
              <div className="text-lg font-semibold text-[var(--av-warning)]">{health.failed_runs}</div>
            </div>
          </div>
          {health.total_automations > 0 && (
            <div className="mb-3">
              <div className="text-xs text-[var(--av-text-muted)] mb-1">Success rate</div>
              <div className="w-full h-2 bg-[var(--av-surface-2)] rounded-full overflow-hidden">
                <div
                  className="h-full bg-[var(--av-success-soft)]0 rounded-full"
                  style={{ width: `${health.total_runs > 0 ? (health.successful_runs / health.total_runs) * 100 : 0}%` }}
                />
              </div>
              <div className="text-xs text-[var(--av-text-muted)] mt-1">
                {health.total_runs > 0 ? Math.round((health.successful_runs / health.total_runs) * 100) : 0}% of {health.total_runs} runs
              </div>
            </div>
          )}
          {health.recent_runs.length > 0 && (
            <div className="space-y-2">
              <div className="text-xs text-[var(--av-text-muted)] font-medium">Recent runs</div>
              {health.recent_runs.slice(0, 8).map((r) => (
                <div key={r.id} className="flex items-center justify-between py-1.5 border-b border-[var(--av-border)] last:border-0">
                  <div className="flex items-center gap-2">
                    {r.status === 'success' ? <CheckCircle2 className="w-3.5 h-3.5 text-[var(--av-success)]" /> : <XCircle className="w-3.5 h-3.5 text-[var(--av-danger)]" />}
                    <span className="text-sm text-[var(--av-text)]">{r.automation_name}</span>
                  </div>
                  <span className="text-xs text-[var(--av-text-muted)]">{formatDateTime(r.executed_at)}</span>
                </div>
              ))}
            </div>
          )}
          {health.total_automations === 0 && (
            <ClaimNote tone="muted">No automations yet. Create automations to see execution health here.</ClaimNote>
          )}
        </section>
      )}

      {/* §N Dead-letter queue — failed automation runs after exhausting retries */}
      {dlq && dlq.authorized && dlq.summary.dead_lettered_count > 0 && (
        <section className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-5 shadow-sm">
          <h2 className="text-sm font-semibold text-[var(--av-text)] mb-3 flex items-center gap-2">
            <Inbox className="w-4 h-4 text-[var(--av-danger)]" />
            Dead-Letter Queue
          </h2>
          <p className="text-xs text-[var(--av-text-muted)] mb-3">Automation runs that failed and exhausted all retries. Review the error, fix the cause, then revive to retry.</p>
          <div className="grid grid-cols-3 gap-3 mb-4">
            <div className="rounded-lg bg-[var(--av-danger-soft)] p-3">
              <div className="text-xs text-[var(--av-text-muted)]">Dead-lettered</div>
              <div className="text-lg font-semibold text-[var(--av-danger)]">{dlq.summary.dead_lettered_count}</div>
            </div>
            <div className="rounded-lg bg-[var(--av-warning-soft)] p-3">
              <div className="text-xs text-[var(--av-text-muted)]">Total failed</div>
              <div className="text-lg font-semibold text-[var(--av-warning)]">{dlq.summary.total_failed}</div>
            </div>
            <div className="rounded-lg bg-[var(--av-success-soft)] p-3">
              <div className="text-xs text-[var(--av-text-muted)]">Recovered via retry</div>
              <div className="text-lg font-semibold text-[var(--av-success)]">{dlq.summary.total_retried}</div>
            </div>
          </div>
          <div className="space-y-2">
            {dlq.dead_lettered.slice(0, 8).map((d) => (
              <div key={d.id} className="flex items-start justify-between gap-3 py-2 border-b border-[var(--av-border)] last:border-0">
                <div className="min-w-0 flex-1">
                  <div className="flex items-center gap-2">
                    <span className="text-sm font-medium text-[var(--av-text)] truncate">{d.automation_name}</span>
                    <span className="rounded bg-red-100 px-1.5 py-0.5 text-[10px] text-[var(--av-danger)]">{d.retry_count} retries</span>
                  </div>
                  <p className="text-xs text-[var(--av-text-muted)] mt-0.5 truncate">{d.error_message || 'Unknown error'}</p>
                  <p className="text-[10px] text-[var(--av-text-muted)] mt-0.5">Failed {formatDateTime(d.executed_at)}</p>
                </div>
                <button
                  onClick={async () => {
                    const ok = await reviveDeadLetteredAutomation(d.id)
                    if (ok) {
                      const fresh = await fetchAutomationDLQHealth(bid!)
                      if (fresh) setDlq(fresh)
                    }
                  }}
                  className="shrink-0 inline-flex items-center gap-1 rounded-md bg-[var(--av-surface-2)] px-2 py-1 text-xs text-[var(--av-text-secondary)] hover:bg-[var(--av-surface-2)]"
                >
                  <RotateCcw className="w-3 h-3" /> Revive
                </button>
              </div>
            ))}
          </div>
        </section>
      )}

      {/* C15/C16 — Cost Governor + infrastructure-cost ledger (owner/admin). */}
      {cost && (
        <section className="max-w-7xl mx-auto px-4 pb-8">
          <h2 className="text-sm font-semibold text-[var(--av-text)] mb-3 flex items-center gap-2">
            <TrendingDown className="w-4 h-4 text-[var(--av-primary)]" />
            Cost Governor & Margin Ledger
          </h2>
          <div className="grid gap-4 md:grid-cols-2">
            <div className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4">
              <p className="text-xs uppercase tracking-wider text-[var(--av-text-muted)] mb-3">Usage limits this month</p>
              <div className="space-y-3">
                {(cost.limits || []).map((l) => {
                  const frac = usageFraction(l)
                  return (
                    <div key={l.provider}>
                      <div className="flex items-center justify-between text-sm">
                        <span className="capitalize text-[var(--av-text)]">{l.provider}</span>
                        <span className="text-xs text-[var(--av-text-muted)]">
                          {l.limit_units == null
                            ? 'unlimited'
                            : `${formatNumber(l.used_units)} / ${formatNumber(l.limit_units)}`}
                        </span>
                      </div>
                      {frac != null && (
                        <div className="mt-1 h-1.5 rounded-full bg-[var(--av-surface-2)]">
                          <div
                            className={`h-1.5 rounded-full ${l.over_limit ? 'bg-[var(--av-warning)]' : 'bg-[var(--av-primary)]'}`}
                            style={{ width: `${Math.max(2, frac * 100)}%` }}
                          />
                        </div>
                      )}
                      {l.over_limit && (
                        <p className="text-xs text-[var(--av-warning)] mt-0.5">{overageLabel(l.overage_action)}</p>
                      )}
                    </div>
                  )
                })}
                {(cost.limits || []).length === 0 && (
                  <p className="text-sm text-[var(--av-text-muted)]">No provider catalog active yet.</p>
                )}
              </div>
            </div>
            <div className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4">
              <p className="text-xs uppercase tracking-wider text-[var(--av-text-muted)] mb-3">Infrastructure-cost margin</p>
              {(cost.ledger || []).length === 0 ? (
                <p className="text-sm text-[var(--av-text-muted)]">No ledger months computed yet.</p>
              ) : (
                <div className="space-y-2">
                  {(cost.ledger || []).slice(0, 6).map((m: LedgerMonth) => {
                    const s = marginStatus(m)
                    return (
                      <div key={m.month} className="flex items-center justify-between text-sm">
                        <span className="text-[var(--av-text-muted)]">{m.month}</span>
                        <span className="text-right">
                          <span className={`text-xs ${s === 'healthy' ? 'text-[var(--av-success)]' : s === 'thin' ? 'text-[var(--av-warning)]' : 'text-[var(--av-danger)]'}`}>
                            {marginStatusLabel(s)}
                          </span>
                          <span className="block text-[var(--av-text)]">
                            margin {formatCents(m.gross_margin_cents)}
                          </span>
                        </span>
                      </div>
                    )
                  })}
                  {(cost.ledger || []).some((m) => m.unpriced_units > 0) && (
                    <p className="text-xs text-[var(--av-warning)]">
                      Some usage is unpriced — excluded from the margin until a rate exists (it is never fabricated).
                    </p>
                  )}
                </div>
              )}
            </div>
          </div>
        </section>
      )}

      {/* Workflow funnel */}
      <section className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-5 shadow-sm">
        <h2 className="text-sm font-semibold text-[var(--av-text)] mb-3 flex items-center gap-2">
          <BarChart3 className="w-4 h-4 text-[var(--av-primary)]" />
          Workflow Completion
        </h2>
        <p className="text-xs text-[var(--av-text-muted)] mb-3">Which workflows get finished vs abandoned. "Abandoned" = started with no completion within 24 hours.</p>
        {wf.length === 0 ? (
          <ClaimNote tone="muted">No workflow activity recorded yet. As your team works through multi-step processes (quotes, invoices, etc.), completion rates will appear here.</ClaimNote>
        ) : (
          <div className="space-y-3">
            {wf.map((w) => (
              <div key={w.workflow} className="space-y-1">
                <div className="flex items-center justify-between text-sm">
                  <span className="font-medium text-[var(--av-text)] capitalize">{w.workflow}</span>
                  <span className="text-[var(--av-text-muted)]">{w.completed} / {w.started} completed</span>
                </div>
                <div className="w-full h-2 bg-[var(--av-surface-2)] rounded-full overflow-hidden">
                  <div
                    className="h-full bg-[var(--av-primary-soft)] rounded-full"
                    style={{ width: `${w.completion_rate ?? 0}%` }}
                  />
                </div>
                <div className="flex items-center justify-between text-xs text-[var(--av-text-muted)]">
                  <span>{w.completion_rate ?? '—'}% completion</span>
                  {w.abandoned > 0 && (
                    <span className="text-[var(--av-warning)] flex items-center gap-1">
                      <AlertTriangle className="w-3 h-3" /> {w.abandoned} abandoned
                    </span>
                  )}
                </div>
              </div>
            ))}
          </div>
        )}
        <ClaimNote tone="muted">Abandonment is inferred (a start with no matching completion within 24h) — not a fact that the user gave up, but a measurable signal.</ClaimNote>
      </section>

      {/* Sector benchmark — how this business compares to its sector (#16) */}
      <section className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-5 shadow-sm">
        <h2 className="text-sm font-semibold text-[var(--av-text)] mb-1 flex items-center gap-2">
          <Globe className="w-4 h-4 text-[var(--av-primary)]600" />
          Sector Benchmark
          <ClaimTag type="INFERENCE" />
        </h2>
        <p className="text-xs text-[var(--av-text-muted)] mb-3">
          How your module adoption compares to other businesses in your sector. Aggregated and anonymized — no individual business is ever identified. First-party data only.
        </p>
        {(() => {
          if (!benchmark || !benchmark.modules || benchmark.modules.length === 0) {
            return <ClaimNote tone="muted">No sector benchmark available yet. As more businesses in your sector configure their workspaces, adoption comparisons will appear here.</ClaimNote>
          }
          return (
            <div className="space-y-3">
              <div className="flex items-center gap-3 text-xs text-[var(--av-text-muted)]">
                <span className="px-2 py-1 rounded-full bg-[var(--av-primary-soft)]50 text-[var(--av-primary)]700 font-medium">
                  Sector: {benchmark.industry}
                </span>
                <span>Sample size: {benchmark.sector_sample_size} business{benchmark.sector_sample_size === 1 ? '' : 'es'}</span>
                {benchmark.sector_sample_size < 5 && (
                  <span className="text-[var(--av-warning)]">Small sample — treat with caution</span>
                )}
              </div>
              {benchmark.modules.slice(0, 10).map((m) => (
                <div key={m.module_key} className="space-y-1">
                  <div className="flex items-center justify-between text-sm">
                    <span className="font-medium text-[var(--av-text)] capitalize flex items-center gap-2">
                      {m.module_key.replace(/_/g, ' ')}
                      {m.i_selected && <span className="text-xs px-1.5 py-0.5 rounded bg-[var(--av-primary-soft)] text-[var(--av-primary)]">you</span>}
                      {m.i_used && <span className="text-xs px-1.5 py-0.5 rounded bg-[var(--av-success-soft)] text-[var(--av-success)]">in use</span>}
                    </span>
                    <span className="text-[var(--av-text-muted)]">{m.sector_adoption_pct ?? '—'}% of sector</span>
                  </div>
                  <div className="w-full h-2 bg-[var(--av-surface-2)] rounded-full overflow-hidden">
                    <div className="h-full bg-[var(--av-primary-soft)]400 rounded-full" style={{ width: `${m.sector_adoption_pct ?? 0}%` }} />
                  </div>
                </div>
              ))}
              <ClaimNote tone="muted">
                Modules you haven't enabled but are popular in your sector may surface as recommendations.
                External market data (industry trends beyond Avenize's customers) is not fabricated — this is a first-party benchmark only.
              </ClaimNote>
            </div>
          )
        })()}
      </section>

      <div className="flex items-center gap-2 text-xs text-[var(--av-text-muted)] pt-2">
        <Settings2 className="w-3 h-3" />
        <span>Owner intelligence reads operational telemetry only. Refreshes as your team uses Avenize.</span>
      </div>
    </div>
  )
}
