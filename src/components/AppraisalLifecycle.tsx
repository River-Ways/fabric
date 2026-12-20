// The appraisal lifecycle, as the screen shows it.
//
// Every action here calls a SECURITY DEFINER RPC that re-checks membership and
// role. The component decides what to OFFER; it never decides what is allowed.

import { useEffect, useState, type ReactNode } from 'react'
import { CheckCircle2, History, PenLine, Send, ShieldCheck } from 'lucide-react'
import { supabase } from '../lib/supabase'
import { useToast } from './Toast'
import { formatDate } from '../lib/format'
import {
  ACKNOWLEDGEMENT_STATES,
  CORRECTABLE_FIELDS,
  acknowledgementLabel,
  acknowledgementRequiresReason,
  availableActions,
  correctionDiff,
  statusLabel,
  type AcknowledgementState,
  type Actor,
  type ReviewSubject,
} from '../lib/appraisalLifecycle'

interface ReviewRow extends ReviewSubject {
  [key: string]: unknown
}

interface CorrectionRow {
  id: string
  reason: string
  changes: Record<string, { from: unknown; to: unknown }>
  created_at: string
  actor?: { full_name?: string } | null
}

interface Props {
  review: ReviewRow
  actor: Actor
  onChanged: () => void
}

const TEXT_FIELDS = ['strengths', 'improvements', 'goals_achieved', 'goals_next_period']
const RATING_FIELDS = [
  'rating_overall',
  'rating_quality',
  'rating_productivity',
  'rating_communication',
  'rating_teamwork',
]

export default function AppraisalLifecycle({ review, actor, onChanged }: Props) {
  const { showToast } = useToast()
  const [busy, setBusy] = useState(false)
  const [ackState, setAckState] = useState<AcknowledgementState>(
    'acknowledged_with_reservations',
  )
  const [ackComment, setAckComment] = useState('')
  const [showAck, setShowAck] = useState(false)
  const [showCorrect, setShowCorrect] = useState(false)
  const [reason, setReason] = useState('')
  const [draft, setDraft] = useState<Record<string, unknown>>({})
  const [history, setHistory] = useState<CorrectionRow[]>([])

  const actions = availableActions(review, actor)

  useEffect(() => {
    let cancelled = false

    async function loadHistory() {
      const { data, error } = await supabase
        .from('performance_review_corrections')
        .select('id, reason, changes, created_at, actor:actor_staff_id(full_name)')
        .eq('review_id', review.id)
        .order('created_at', { ascending: false })

      if (cancelled || error) return
      setHistory((data as CorrectionRow[]) || [])
    }

    loadHistory()
    return () => {
      cancelled = true
    }
  }, [review.id])

  function openCorrection() {
    const initial: Record<string, unknown> = {}
    for (const field of CORRECTABLE_FIELDS) {
      if (field in review) initial[field] = review[field]
    }
    setDraft(initial)
    setReason('')
    setShowCorrect(true)
    setShowAck(false)
  }

  async function run(rpc: string, params: Record<string, unknown>, message: string) {
    setBusy(true)
    try {
      const { error } = await supabase.rpc(rpc, params)
      if (error) throw error
      showToast(message, 'success')
      setShowAck(false)
      setShowCorrect(false)
      onChanged()
    } catch (error) {
      console.error(`${rpc} failed:`, error)
      showToast(
        error instanceof Error ? error.message : 'The review could not be updated',
        'error',
      )
    } finally {
      setBusy(false)
    }
  }

  async function acknowledge() {
    if (acknowledgementRequiresReason(ackState) && ackComment.trim() === '') {
      showToast('Say why you are reserving judgement or declining', 'error')
      return
    }
    await run(
      'acknowledge_performance_review',
      {
        p_review_id: review.id,
        p_state: ackState,
        p_comment: ackComment.trim() || null,
      },
      ackState === 'acknowledged'
        ? 'Acknowledged. This records that you saw the review, not that you agree with it.'
        : 'Your response has been recorded',
    )
  }

  async function correct() {
    const changes = correctionDiff(review, draft)
    if (Object.keys(changes).length === 0) {
      showToast('Nothing has changed', 'error')
      return
    }
    if (reason.trim().length < 10) {
      showToast('Give a reason of at least 10 characters', 'error')
      return
    }
    await run(
      'correct_performance_review',
      { p_review_id: review.id, p_reason: reason.trim(), p_changes: changes },
      'Correction recorded and the original kept',
    )
  }

  return (
    <div className="mt-4 pt-4 border-t border-[var(--av-border)]">
      <div className="flex flex-wrap items-center gap-2 text-xs">
        <span className="px-2 py-1 rounded-full bg-[var(--av-primary-soft)] text-[var(--av-primary)] font-medium">
          {statusLabel(review.status)}
        </span>
        <span className="px-2 py-1 rounded-full bg-[var(--av-surface)] border border-[var(--av-border)] text-[var(--av-text-muted)]">
          {acknowledgementLabel(review.acknowledgement_state)}
        </span>
        {review.corrected_at ? (
          <span className="text-[var(--av-text-disabled)]">
            Corrected {formatDate(new Date(String(review.corrected_at)))}
          </span>
        ) : null}
      </div>

      <div className="flex flex-wrap gap-2 mt-3">
        {actions.includes('submit_self') && (
          <ActionButton
            icon={<Send className="w-4 h-4" />}
            label="Submit self-assessment"
            disabled={busy}
            onClick={() =>
              run('submit_performance_review', { p_review_id: review.id }, 'Self-assessment submitted')
            }
          />
        )}
        {actions.includes('submit_manager') && (
          <ActionButton
            icon={<Send className="w-4 h-4" />}
            label="Send to manager review"
            disabled={busy}
            onClick={() =>
              run('submit_performance_review', { p_review_id: review.id }, 'Sent to manager review')
            }
          />
        )}
        {actions.includes('sign_off') && (
          <ActionButton
            icon={<ShieldCheck className="w-4 h-4" />}
            label="Sign off"
            disabled={busy}
            onClick={() =>
              run('sign_off_performance_review', { p_review_id: review.id }, 'Review signed off')
            }
          />
        )}
        {actions.includes('acknowledge') && (
          <ActionButton
            icon={<CheckCircle2 className="w-4 h-4" />}
            label="Respond"
            disabled={busy}
            onClick={() => {
              setShowAck(!showAck)
              setShowCorrect(false)
            }}
          />
        )}
        {actions.includes('correct') && (
          <ActionButton
            icon={<PenLine className="w-4 h-4" />}
            label="Correct"
            disabled={busy}
            onClick={openCorrection}
          />
        )}
      </div>

      {showAck && (
        <div className="mt-3 p-3 rounded-lg bg-[var(--av-surface)] border border-[var(--av-border)] space-y-2">
          <p className="text-xs text-[var(--av-text-muted)]">
            Acknowledging records that you have seen and discussed this review. It does not
            mean you agree with the rating.
          </p>
          {ACKNOWLEDGEMENT_STATES.map((state) => (
            <label key={state} className="flex items-center gap-2 text-sm text-[var(--av-text-secondary)]">
              <input
                type="radio"
                name={`ack-${review.id}`}
                checked={ackState === state}
                onChange={() => setAckState(state)}
              />
              {acknowledgementLabel(state)}
            </label>
          ))}
          <textarea
            value={ackComment}
            onChange={(e) => setAckComment(e.target.value)}
            aria-label="Your response"
            placeholder={
              acknowledgementRequiresReason(ackState)
                ? 'Say why (required)'
                : 'Anything you want on the record (optional)'
            }
            className="w-full px-3 py-2 border border-[var(--av-border)] rounded-lg text-sm"
            rows={2}
          />
          <button
            onClick={acknowledge}
            disabled={busy}
            className="px-3 py-2 bg-[var(--av-primary)] text-white rounded-lg text-sm disabled:opacity-50"
          >
            Record my response
          </button>
        </div>
      )}

      {showCorrect && (
        <div className="mt-3 p-3 rounded-lg bg-[var(--av-surface)] border border-[var(--av-border)] space-y-3">
          <p className="text-xs text-[var(--av-text-muted)]">
            A correction keeps the original value. It is recorded with your name, the time and
            the reason you give.
          </p>
          <div className="grid grid-cols-2 md:grid-cols-5 gap-2">
            {RATING_FIELDS.map((field) => (
              <label key={field} className="text-xs text-[var(--av-text-muted)]">
                {field.replace('rating_', '').replace('_', ' ')}
                <input
                  type="number"
                  min={1}
                  max={5}
                  step={0.5}
                  value={String(draft[field] ?? '')}
                  onChange={(e) =>
                    setDraft({ ...draft, [field]: e.target.value === '' ? null : Number(e.target.value) })
                  }
                  className="mt-1 w-full px-2 py-1 border border-[var(--av-border)] rounded-lg text-sm"
                />
              </label>
            ))}
          </div>
          {TEXT_FIELDS.map((field) => (
            <label key={field} className="block text-xs text-[var(--av-text-muted)]">
              {field.replace(/_/g, ' ')}
              <textarea
                value={String(draft[field] ?? '')}
                onChange={(e) => setDraft({ ...draft, [field]: e.target.value })}
                className="mt-1 w-full px-2 py-1 border border-[var(--av-border)] rounded-lg text-sm"
                rows={2}
              />
            </label>
          ))}
          <textarea
            value={reason}
            onChange={(e) => setReason(e.target.value)}
            aria-label="Reason for the correction"
            placeholder="Why is this being corrected? (required, 10+ characters)"
            className="w-full px-3 py-2 border border-[var(--av-border)] rounded-lg text-sm"
            rows={2}
          />
          <button
            onClick={correct}
            disabled={busy}
            className="px-3 py-2 bg-[var(--av-primary)] text-white rounded-lg text-sm disabled:opacity-50"
          >
            Record correction
          </button>
        </div>
      )}

      {history.length > 0 && (
        <div className="mt-3">
          <h4 className="flex items-center gap-1 text-xs font-medium text-[var(--av-text-muted)] uppercase mb-2">
            <History className="w-3 h-3" /> Correction history
          </h4>
          <ul className="space-y-2">
            {history.map((row) => (
              <li key={row.id} className="text-xs text-[var(--av-text-secondary)]">
                <span className="font-medium">{row.actor?.full_name || 'Unknown'}</span>
                {' · '}
                {formatDate(new Date(row.created_at))}
                {' — '}
                {row.reason}
                <span className="block text-[var(--av-text-disabled)]">
                  {Object.entries(row.changes || {})
                    .map(([field, change]) => `${field}: ${String(change.from)} → ${String(change.to)}`)
                    .join(', ')}
                </span>
              </li>
            ))}
          </ul>
        </div>
      )}
    </div>
  )
}

function ActionButton({
  icon,
  label,
  disabled,
  onClick,
}: {
  icon: ReactNode
  label: string
  disabled: boolean
  onClick: () => void
}) {
  return (
    <button
      onClick={onClick}
      disabled={disabled}
      className="flex items-center gap-2 px-3 py-2 bg-[var(--av-surface)] border border-[var(--av-border)] rounded-lg text-sm hover:bg-[var(--av-surface-2)] disabled:opacity-50"
    >
      {icon}
      {label}
    </button>
  )
}
