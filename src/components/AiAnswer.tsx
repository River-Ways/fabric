/**
 * AiAnswer — the canonical rendering of one assistant turn.
 *
 * Sarah's answer is not a paragraph. It is: what she says, the business objects
 * she is talking about, where that came from, and what you can do next. Every
 * AI surface renders an answer through this component so the assistant behaves
 * consistently wherever it is opened.
 *
 * States (thinking / streaming / error / retrying / cancelled / complete) come
 * from the aiMessageState primitive; nothing here invents its own state names.
 */

import { AlertTriangle, Ban, Loader2, RefreshCw, Sparkles } from 'lucide-react'
import type { ReactNode } from 'react'
import {
  aiMessageStateLabel,
  aiMessageStateRecovery,
  canRetryAiMessage,
  isAiMessageBusy,
  type AiMessageState,
} from '../lib/aiMessageState'
import { humanizeSources } from '../lib/businessObject'
import { BusinessObjectCard } from './BusinessObjectCard'
import type { BusinessObject } from '../lib/businessObject'

export function AiAnswer({
  state,
  content,
  sources,
  objects,
  children,
  onRetry,
  onOpenObject,
  onObjectAction,
}: {
  state: AiMessageState
  content?: string
  sources?: Array<string | null | undefined> | null
  objects?: BusinessObject[]
  children?: ReactNode
  onRetry?: () => void
  onOpenObject?: (object: BusinessObject) => void
  onObjectAction?: Parameters<typeof BusinessObjectCard>[0]['onAction']
}) {
  const busy = isAiMessageBusy(state)
  const sourceLabels = humanizeSources(sources)
  const hasBody = Boolean(content && content.trim())

  return (
    <div className="space-y-2" role={state === 'error' ? 'alert' : 'status'}>
      <div className="flex items-center gap-1.5 text-[11px] font-medium text-[var(--av-primary)]">
        <Sparkles size={12} aria-hidden="true" /> Sarah
      </div>

      {busy ? (
        <p className="flex items-center gap-2 text-xs text-[var(--av-text-muted)]">
          <Loader2 size={13} className="animate-spin text-[var(--av-primary)]" aria-hidden="true" />
          {aiMessageStateLabel(state)}
        </p>
      ) : null}

      {state === 'error' || state === 'cancelled' ? (
        <div className="rounded-lg border border-[var(--av-border)] p-2.5 space-y-1">
          <p className="flex items-center gap-1.5 text-xs font-medium text-[var(--av-text)]">
            {state === 'error' ? <AlertTriangle size={13} aria-hidden="true" /> : <Ban size={13} aria-hidden="true" />}
            {aiMessageStateLabel(state)}
          </p>
          <p className="text-[11px] text-[var(--av-text-muted)]">{aiMessageStateRecovery(state)}</p>
          {onRetry && canRetryAiMessage(state) ? (
            <button
              type="button"
              onClick={onRetry}
              className="mt-1 inline-flex items-center gap-1.5 text-[11px] px-2.5 py-1.5 rounded-full border border-[var(--av-border)] text-[var(--av-text)] hover:border-[var(--av-primary)] hover:text-[var(--av-primary)] transition"
            >
              <RefreshCw size={11} /> Try again
            </button>
          ) : null}
        </div>
      ) : null}

      {hasBody ? <p className="text-sm text-[var(--av-text)] whitespace-pre-wrap">{content}</p> : null}

      {objects?.length ? (
        <div className="space-y-2">
          {objects.map((object, index) => (
            <BusinessObjectCard
              key={`${object.type}-${object.title}-${index}`}
              object={object}
              onOpen={onOpenObject}
              onAction={onObjectAction}
            />
          ))}
        </div>
      ) : null}

      {children}

      {sourceLabels.length ? (
        <div className="pt-2 border-t border-[var(--av-border)]">
          <p className="text-[10px] text-[var(--av-text-muted)]">
            Based on: {sourceLabels.join(' · ')}
          </p>
        </div>
      ) : null}
    </div>
  )
}

export default AiAnswer
