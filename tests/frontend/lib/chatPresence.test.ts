import { describe, expect, it } from 'vitest'
import { summarizeChatPresenceSessions } from '../../../src/lib/chatPresence'

describe('Avenize Connect presence session counting', () => {
  it('excludes the current tab and counts remote sessions', () => {
    expect(summarizeChatPresenceSessions({
      'this-tab': [{ is_typing: false }],
      'other-tab-a': [{ is_typing: false }],
      'other-tab-b': [{ is_typing: false }],
    }, 'this-tab')).toEqual({ activeSessionCount: 2, typingSessionCount: 0 })
  })

  it('does not trust forged staff identity fields in client metadata', () => {
    const result = summarizeChatPresenceSessions({
      'this-tab': [],
      'remote-tab': [{ staff_id: 'owner-of-another-session', is_typing: true, typing_at: '2026-11-19T12:00:00.000Z' }],
    }, 'this-tab', Date.parse('2026-11-19T12:00:01.000Z'))
    expect(result).toEqual({ activeSessionCount: 1, typingSessionCount: 1 })
    expect(result).not.toHaveProperty('staffIds')
  })

  it('ignores stale, malformed and future typing timestamps', () => {
    const now = Date.parse('2026-11-19T12:00:10.000Z')
    expect(summarizeChatPresenceSessions({
      stale: [{ is_typing: true, typing_at: '2026-11-19T12:00:00.000Z' }],
      malformed: [{ is_typing: true, typing_at: 'not-a-date' }],
      future: [{ is_typing: true, typing_at: '2026-11-19T12:00:11.000Z' }],
      valid: [{ is_typing: true, typing_at: '2026-11-19T12:00:08.000Z' }],
    }, 'self', now)).toEqual({ activeSessionCount: 4, typingSessionCount: 1 })
  })

  it('counts multiple tabs as sessions, not as distinct people', () => {
    expect(summarizeChatPresenceSessions({
      tabA: [{ is_typing: false, staff_id: 'same-staff' }],
      tabB: [{ is_typing: false, staff_id: 'same-staff' }],
    }, 'self')).toEqual({ activeSessionCount: 2, typingSessionCount: 0 })
  })
})
