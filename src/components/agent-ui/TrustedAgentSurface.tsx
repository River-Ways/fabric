import type { AgentSurface } from '../../lib/agent-ui/schema'

type Props = {
  surface: AgentSurface
  onAction: (actionId: string) => void
  allowedActions: ReadonlySet<string>
}

export default function TrustedAgentSurface({ surface, onAction, allowedActions }: Props) {
  return (
    <section aria-label={surface.title} className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4 space-y-3">
      <header>
        <h2 className="font-semibold text-[var(--av-text)]">{surface.title}</h2>
        {surface.description && <p className="mt-1 text-sm text-[var(--av-text-secondary)]">{surface.description}</p>}
      </header>
      <div className="space-y-3">
        {surface.nodes.map(node => {
          if (node.type === 'text') {
            const toneClass = node.tone === 'success' ? 'text-emerald-700' : node.tone === 'warning' ? 'text-amber-700' : node.tone === 'muted' ? 'text-[var(--av-text-muted)]' : 'text-[var(--av-text)]'
            return <p key={node.id} className={`text-sm ${toneClass}`}>{node.text}</p>
          }
          if (node.type === 'metric') return (
            <div key={node.id} className="rounded-xl bg-[var(--av-bg)] p-3">
              <p className="text-xs text-[var(--av-text-muted)]">{node.label}</p>
              <p className="text-xl font-semibold text-[var(--av-text)]">{node.value}</p>
              {node.detail && <p className="text-xs text-[var(--av-text-secondary)]">{node.detail}</p>}
            </div>
          )
          if (!allowedActions.has(node.actionId)) return null
          return <button key={node.id} type="button" onClick={() => onAction(node.actionId)}
            className={node.variant === 'primary'
              ? 'rounded-xl bg-[var(--av-primary)] px-4 py-2 text-sm font-medium text-white'
              : 'rounded-xl border border-[var(--av-border)] px-4 py-2 text-sm font-medium text-[var(--av-text)]'}>
            {node.label}
          </button>
        })}
      </div>
    </section>
  )
}
