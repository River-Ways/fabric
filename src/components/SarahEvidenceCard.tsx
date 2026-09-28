import { formatDateTime } from '../lib/format'
import { formatDate, formatDateTime, formatTime } from '../lib/format'
import { CheckCircle2, AlertTriangle, ShieldAlert, Database } from 'lucide-react'
import type { SarahAdjudicationResult } from '../lib/sarahAdjudication'

function statusMeta(status: SarahAdjudicationResult['status']) {
  if (status === 'verified') return { label: 'Verified', Icon: CheckCircle2 }
  if (status === 'partially_verified') return { label: 'Partially verified', Icon: AlertTriangle }
  return { label: 'Blocked', Icon: ShieldAlert }
}

export function SarahEvidenceCard({ result }: { result: SarahAdjudicationResult }) {
  const { label, Icon } = statusMeta(result.status)
  return (
    <div className="mt-3 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-3 space-y-3">
      <div className="flex items-center justify-between gap-3">
        <div className="flex items-center gap-2 text-xs font-semibold text-[var(--av-text)]">
          <Icon size={14} className="text-[var(--av-primary)]" />
          Evidence · {label}
        </div>
        {result.specialist && <span className="text-[10px] uppercase tracking-wide text-[var(--av-text-muted)]">{result.specialist.replaceAll('-', ' ')}</span>}
      </div>
      <p className="text-xs text-[var(--av-text-muted)]">{result.verification}</p>
      {result.evidence.length > 0 ? (
        <div className="space-y-2">
          {result.evidence.map((item, index) => (
            <div key={`${item.source}-${item.metric}-${index}`} className="rounded-lg border border-[var(--av-border)] p-2.5">
              <div className="flex items-start gap-2">
                <Database size={12} className="mt-0.5 text-[var(--av-text-muted)]" />
                <div className="min-w-0 flex-1">
                  <div className="text-[11px] font-medium text-[var(--av-text)]">{item.metric}</div>
                  <div className="text-[11px] text-[var(--av-text-muted)] mt-0.5 break-words">{typeof item.value === 'string' ? item.value : JSON.stringify(item.value)}</div>
                  <div className="flex flex-wrap gap-x-3 gap-y-1 mt-1 text-[10px] text-[var(--av-text-muted)]">
                    <span>Source: {item.source}</span>
                    <span>Confidence: {item.confidence}</span>
                    <span>Observed: {formatDateTime(item.observedAt)}</span>
                  </div>
                  {item.uncertainty && <div className="text-[10px] text-[var(--av-text-muted)] mt-1">Uncertainty: {item.uncertainty}</div>}
                </div>
              </div>
            </div>
          ))}
        </div>
      ) : (
        <div className="text-[11px] text-[var(--av-text-muted)]">No supporting evidence was available, so Sarah will not present a verified business claim.</div>
      )}
      {result.limitations.length > 0 && (
        <div className="pt-2 border-t border-[var(--av-border)]">
          <div className="text-[10px] font-semibold uppercase tracking-wide text-[var(--av-text-muted)] mb-1">Limitations</div>
          <ul className="space-y-1 text-[10px] text-[var(--av-text-muted)] list-disc pl-4">
            {result.limitations.map((item, index) => <li key={`${item}-${index}`}>{item}</li>)}
          </ul>
        </div>
      )}
    </div>
  )
}
