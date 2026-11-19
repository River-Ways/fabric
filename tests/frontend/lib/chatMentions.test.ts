import { describe, expect, it } from 'vitest'
import { extractChatMentionUserIds } from '../../../src/lib/chatMentions'

const alex = { user_id: 'user-alex', full_name: 'Alex', name: 'Alex' }
const alexSmith = { user_id: 'user-alex-smith', full_name: 'Alex Smith', name: 'Alex Smith' }

const mentionCases: Array<[string, string[]]> = [
    ['@Alex please review', ['user-alex']],
    ['Please ask @Alex, today', ['user-alex']],
    ['@Alexander please review', []],
    ['person@Alex.com', []],
    ['person @Alex.com', []],
    ['@Alex. Thanks', ['user-alex']],
    ['@Alex.com', []],
    ['@Alex Smith please review', ['user-alex-smith']],
    ['@Alex and @Alex Smith', ['user-alex', 'user-alex-smith']],
  ]

describe('Avenize Connect mention extraction', () => {
  it.each(mentionCases)('matches complete mention tokens in %s', (message, expected) => {
    expect(extractChatMentionUserIds(message, [alex, alexSmith])).toEqual(expected)
  })

  it('does not return inactive or unlinked staff candidates', () => {
    expect(extractChatMentionUserIds('@Alex @Unlinked', [
      alex,
      { user_id: null, full_name: 'Unlinked', name: 'Unlinked' },
    ])).toEqual(['user-alex'])
  })

  it('does not return the same user more than once', () => {
    expect(extractChatMentionUserIds('@Alex and @Alex!', [alex])).toEqual(['user-alex'])
  })
})
