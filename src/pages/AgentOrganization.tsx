import { useEffect, useState } from 'react'
import { Bot, CheckCircle2, ShieldCheck, Loader2, PauseCircle } from 'lucide-react'
import { useAuth } from '../lib/AuthContext'
import { bootstrapAndListAgents, type AvenizeAgentDefinition } from '../lib/aiAgentRegistry'

const statusLabel: Record<AvenizeAgentDefinition['status'], string> = {
  active: 'Active',
  configured: 'Configured',
  paused: 'Paused',
  retired: 'Retired',
}

export default function AgentOrganization() {
  const { staff } = useAuth()
  const [agents, setAgents] = useState<AvenizeAgentDefinition[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    if (!staff?.business_id) return
    let active = true
    setLoading(true)
    bootstrapAndListAgents(staff.business_id)
      .then(rows => { if (active) setAgents(rows) })
      .catch(err => { if (active) setError(err instanceof Error ? err.message : 'Agent registry unavailable') })
      .finally(() => { if (active) setLoading(false) })
    return () => { active = false }
  }, [staff?.business_id])

  return (
    <div className="p-4 md:p-6 max-w-7xl mx-auto">
      <div className="mb-6">
        <div className="flex items-center gap-2 text-[var(--av-primary)]">
          <Bot size={20} />
          <span className="text-xs font-semibold uppercase tracking-[0.12em]">Agent organization</span>
        </div>
        <h1 className="mt-1 text-2xl md:text-3xl font-bold text-[var(--av-text)]">A governed team of business agents.</h1>
        <p className="mt-2 max-w-2xl text-sm text-[var(--av-text-secondary)]">
          Agents coordinate skills and approved tools. They do not become a second source of truth, bypass permissions, or silently take consequential actions.
        </p>
      </div>

      <div className="av-card p-4 mb-6 flex flex-wrap gap-4 text-xs text-[var(--av-text-muted)]">
        <span className="inline-flex items-center gap-2"><ShieldCheck size={15} /> Tenant-scoped</span>
        <span className="inline-flex items-center gap-2"><CheckCircle2 size={15} /> Evidence-first</span>
        <span className="inline-flex items-center gap-2"><PauseCircle size={15} /> Human approval for consequential actions</span>
      </div>

      {loading && <div className="av-card p-10 flex justify-center"><Loader2 className="animate-spin text-[var(--av-primary)]" /></div>}
      {!loading && error && <div className="av-card p-5 text-sm text-[var(--av-text-secondary)]">The agent registry is unavailable right now. Your operational records remain unaffected.</div>}

      {!loading && !error && (
        <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-4">
          {agents.map(agent => (
            <article key={agent.id} className="av-card p-5">
              <div className="flex items-start justify-between gap-3">
                <div>
                  <p className="text-xs uppercase tracking-wider text-[var(--av-text-muted)]">{agent.owner}</p>
                  <h2 className="mt-1 text-lg font-semibold text-[var(--av-text)]">{agent.display_name}</h2>
                  <p className="mt-1 text-sm text-[var(--av-text-secondary)]">{agent.role}</p>
                </div>
                <span className="text-xs rounded-full px-2 py-1 border border-[var(--av-border)] text-[var(--av-text-muted)]">{statusLabel[agent.status]}</span>
              </div>

              <div className="mt-5">
                <p className="text-xs font-medium text-[var(--av-text-muted)]">Skills</p>
                <div className="flex flex-wrap gap-1.5 mt-2">
                  {agent.skills.map(skill => <span key={skill} className="rounded-lg bg-[var(--av-surface-2)] px-2 py-1 text-xs text-[var(--av-text)]">{skill}</span>)}
                </div>
              </div>

              <div className="mt-5 pt-4 border-t border-[var(--av-border)] text-xs text-[var(--av-text-muted)]">
                <p>Evidence: {String(agent.evidence_policy.material_claims ?? agent.evidence_policy.financial_claims ?? agent.evidence_policy.technical_claims ?? 'required')}</p>
                <p className="mt-1">Approval: {String(Object.values(agent.approval_policy)[0] ?? 'policy controlled')}</p>
              </div>
            </article>
          ))}
        </div>
      )}
    </div>
  )
}
