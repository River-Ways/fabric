/**
 * AI message state primitive.
 *
 * Every AI surface (Sarah chat, the floating Sarah panel, meeting chat) must
 * agree on the same message lifecycle, or the assistant behaves differently
 * depending on where you opened it. This module owns that lifecycle and the
 * rules for what a user may do in each state. It is deterministic and
 * dependency-free so it can be unit-tested without rendering.
 */

export const AI_MESSAGE_STATES = [
  'thinking',
  'streaming',
  'complete',
  'error',
  'retrying',
  'cancelled',
] as const

export type AiMessageState = (typeof AI_MESSAGE_STATES)[number]

/** States where the assistant is still working — the composer must offer Stop. */
const BUSY_STATES: readonly AiMessageState[] = ['thinking', 'streaming', 'retrying']

/** States a user can ask the assistant to try again from. */
const RETRYABLE_STATES: readonly AiMessageState[] = ['error', 'cancelled']

export function isAiMessageBusy(state: AiMessageState): boolean {
  return BUSY_STATES.includes(state)
}

export function canRetryAiMessage(state: AiMessageState): boolean {
  return RETRYABLE_STATES.includes(state)
}

export function canCancelAiMessage(state: AiMessageState): boolean {
  return BUSY_STATES.includes(state)
}

/**
 * User-facing wording for a state. Never expose transport or provider detail:
 * "the request was aborted" is not a sentence a business owner should read.
 */
export function aiMessageStateLabel(state: AiMessageState): string {
  switch (state) {
    case 'thinking':
      return 'Sarah is planning and analysing your business…'
    case 'streaming':
      return 'Sarah is answering…'
    case 'retrying':
      return 'Trying that again…'
    case 'complete':
      return ''
    case 'error':
      return 'Sarah could not answer that.'
    case 'cancelled':
      return 'You stopped that response.'
  }
}

/** Honest recovery guidance — always says whether anything changed. */
export function aiMessageStateRecovery(state: AiMessageState): string {
  switch (state) {
    case 'error':
      return 'Nothing in your business records changed. You can ask again.'
    case 'cancelled':
      return 'Nothing in your business records changed. Ask again whenever you are ready.'
    default:
      return ''
  }
}

/**
 * Derive the state for an assistant turn from transport facts. Kept separate
 * from the component so the mapping is testable and consistent everywhere.
 */
export function deriveAssistantState(input: {
  cancelled?: boolean
  error?: boolean
  settled?: boolean
  streamed?: boolean
}): AiMessageState {
  if (input.error) return 'error'
  if (input.cancelled) return 'cancelled'
  if (!input.settled) return input.streamed ? 'streaming' : 'thinking'
  return 'complete'
}
