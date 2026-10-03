import { ShieldCheck, Network, Bot, CheckCircle2, Clock3, LockKeyhole } from 'lucide-react'
import { AVENIZE_CAPABILITIES, capabilityStatusSummary, type CapabilityStatus } from '../lib/avenizeCapabilityRegistry'

const STATUS_LABEL: Record<CapabilityStatus, string> = {
  native: 'Native',
  implemented: 'Implemented',
  'native-foundation': 'Native foundation',
  'operator-ready': 'Operator ready',
  closed: 'Closed',
}

const STATUS_TONE: Record<CapabilityStatus, string> = {
  native: 'border-[var(--av-success)]/30 bg-[var(--av-success-soft)]',
  implemented: 'border-[var(--av-primary)]/30 bg-[var(--av-primary-soft)]',
  'native-foundation': 'border-[var(--av-border)] bg-[var(--av-surface-2)]',
  'operator-ready': 'border-[var(--av-warning)]/30 bg-[var(--av-warning-soft)]',
  closed: 'border-[var(--av-border)] bg-[var(--av-surface-2)]',
}

export default function CapabilityRegistry() {
  const summary = capabilityStatusSummary()

  return (
    <div className="p-4 md:p-6 max-w-7xl mx-auto">
      <div className="mb-6 flex flex-col gap-3 md:flex-row md:items-end md:justify-between">
        <div>
          <div className="flex items-center gap-2 text-[var(--av-primary)]">
            <Network size={20} />
            <span className="text-xs font-semibold uppercase tracking-[0.12em]">Capability system</span>
          </div>
          <h1 className="mt-1 text-2xl md:text-3xl font-bold text-[var(--av-text)]">Know what Avenize can do.</h1>
          <p className="mt-2 max-w-2xl text-sm text-[var(--av-text-secondary)]">
            A governed registry connects skills, agents and tools without turning external patterns into unreviewed dependencies.
          </p>
        </div>
        <div className="flex items-center gap-2 text-xs text-[var(--av-text-muted)]">
          <ShieldCheck size={15} />
          Governed capability inventory
        </div>
      </div>

      <div className="grid grid-cols-2 md:grid-cols-5 gap-3 mb-6">
        {(Object.keys(summary) as CapabilityStatus[]).map(status => (
          <div key={status} className="av-card p-4">
            <p className="text-xs text-[var(--av-text-muted)]">{STATUS_LABEL[status]}</p>
            <p className="mt-1 text-2xl font-semibold text-[var(--av-text)]">{summary[status]}</p>
          </div>
        ))}
      </div>

      <div className="av-card p-5 md:p-6">
        <div className="flex items-center gap-2 mb-4">
          <LockKeyhole size={17} className="text-[var(--av-primary)]" />
          <h2 className="font-semibold text-[var(--av-text)]">Capability registry</h2>
        </div>
        <div className="grid grid-cols-1 lg:grid-cols-2 gap-3">
          {AVENIZE_CAPABILITIES.map(capability => (
            <article key={capability.id} className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4">
              <div className="flex items-start justify-between gap-3">
                <div className="min-w-0">
                  <h3 className="font-semibold text-sm text-[var(--av-text)]">{capability.id}</h3>
                  <p className="mt-1 text-xs text-[var(--av-text-muted)]">Owner: {capability.owner}</p>
                </div>
                <span className={`shrink-0 rounded-full border px-2 py-1 text-[11px] ${STATUS_TONE[capability.status]}`}>
                  {STATUS_LABEL[capability.status]}
                </span>
              </div>
              <div className="mt-4 flex flex-wrap gap-1.5">
                {capability.patterns.map(pattern => (
                  <span key={pattern} className="rounded-lg bg-[var(--av-surface-2)] px-2 py-1 text-xs text-[var(--av-text)]">{pattern}</span>
                ))}
              </div>
              <div className="mt-4 flex items-center gap-2 text-xs text-[var(--av-text-muted)]">
                {capability.status === 'implemented' ? <CheckCircle2 size={14} /> : capability.status === 'operator-ready' ? <Clock3 size={14} /> : <Bot size={14} />}
                <span>Risk: {capability.risk}</span>
              </div>
            </article>
          ))}
        </div>
      </div>
    </div>
  )
}
