import { describe, expect, it } from 'vitest'
import {
  AI_MESSAGE_STATES,
  aiMessageStateLabel,
  aiMessageStateRecovery,
  canCancelAiMessage,
  canRetryAiMessage,
  deriveAssistantState,
  isAiMessageBusy,
} from '../../../src/lib/aiMessageState'

describe('AI message states', () => {
  it('treats only in-flight states as busy', () => {
    for (const state of AI_MESSAGE_STATES) {
      const expected = state === 'thinking' || state === 'streaming' || state === 'retrying'
      expect(isAiMessageBusy(state)).toBe(expected)
    }
  })

  it('allows cancel only while the assistant is working', () => {
    expect(canCancelAiMessage('thinking')).toBe(true)
    expect(canCancelAiMessage('streaming')).toBe(true)
    expect(canCancelAiMessage('complete')).toBe(false)
    expect(canCancelAiMessage('error')).toBe(false)
    expect(canCancelAiMessage('cancelled')).toBe(false)
  })

  it('allows retry only from failure states', () => {
    expect(canRetryAiMessage('error')).toBe(true)
    expect(canRetryAiMessage('cancelled')).toBe(true)
    expect(canRetryAiMessage('thinking')).toBe(false)
    expect(canRetryAiMessage('complete')).toBe(false)
  })

  it('never exposes technical transport wording to a user', () => {
    const banned = ['abort', 'abortcontroller', 'fetch', 'network', 'http', 'undefined', 'null', '500', 'exception']
    for (const state of AI_MESSAGE_STATES) {
      const text = `${aiMessageStateLabel(state)} ${aiMessageStateRecovery(state)}`.toLowerCase()
      for (const word of banned) expect(text).not.toContain(word)
    }
  })

  it('always states that nothing changed on failure, so the user is not left unsure', () => {
    expect(aiMessageStateRecovery('error')).toContain('Nothing in your business records changed')
    expect(aiMessageStateRecovery('cancelled')).toContain('Nothing in your business records changed')
    expect(aiMessageStateRecovery('complete')).toBe('')
  })

  it('returns a non-empty label for every non-complete state', () => {
    for (const state of AI_MESSAGE_STATES) {
      if (state === 'complete') expect(aiMessageStateLabel(state)).toBe('')
      else expect(aiMessageStateLabel(state).length).toBeGreaterThan(0)
    }
  })
})

describe('deriveAssistantState', () => {
  it('is thinking before anything arrives', () => {
    expect(deriveAssistantState({})).toBe('thinking')
  })

  it('reports streaming once output has started but not settled', () => {
    expect(deriveAssistantState({ streamed: true })).toBe('streaming')
  })

  it('prefers error over cancelled and settled over in-flight', () => {
    expect(deriveAssistantState({ error: true, cancelled: true })).toBe('error')
    expect(deriveAssistantState({ cancelled: true, settled: true })).toBe('cancelled')
    expect(deriveAssistantState({ settled: true, streamed: true })).toBe('complete')
  })

  it('never reports an in-flight state for a cancelled turn', () => {
    expect(isAiMessageBusy(deriveAssistantState({ cancelled: true }))).toBe(false)
  })
})