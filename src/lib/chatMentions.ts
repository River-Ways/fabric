export type ChatMentionCandidate = {
  user_id: string | null
  full_name: string | null
  name: string
}

/**
 * Return complete display-name mentions. Longer names take precedence when
 * one display name is the prefix of another (for example, Alex Smith vs Alex).
 * The database still performs the final channel-membership check.
 */
export function extractChatMentionUserIds(
  message: string,
  members: readonly ChatMentionCandidate[],
): string[] {
  const messageText = message.toLowerCase()
  const matchedRanges: Array<{ start: number; end: number; userId: string }> = []
  const candidates = members
    .filter((member) => Boolean(member.user_id))
    .map((member) => ({
      userId: member.user_id as string,
      label: (member.full_name || member.name).trim().toLowerCase(),
    }))
    .filter((member) => member.label.length > 0)
    .sort((a, b) => b.label.length - a.label.length)

  for (const member of candidates) {
    const mentionToken = `@${member.label}`
    let mentionIndex = messageText.indexOf(mentionToken)

    while (mentionIndex >= 0) {
      const before = mentionIndex === 0 ? '' : messageText[mentionIndex - 1]
      const afterIndex = mentionIndex + mentionToken.length
      const after = afterIndex >= messageText.length ? '' : messageText[afterIndex]
      const startsAtBoundary = mentionIndex === 0 || /\\s/.test(before)
      const endsAtBoundary =
        afterIndex === messageText.length ||
        /[\\s,!?:;]/.test(after) ||
        (after === '.' && (afterIndex + 1 === messageText.length || /\\s/.test(messageText[afterIndex + 1])))
      const overlapsLongerMention = matchedRanges.some(
        ({ start, end }) => mentionIndex < end && afterIndex > start,
      )

      if (startsAtBoundary && endsAtBoundary && !overlapsLongerMention) {
        matchedRanges.push({ start: mentionIndex, end: afterIndex, userId: member.userId })
        break
      }

      mentionIndex = messageText.indexOf(mentionToken, mentionIndex + 1)
    }
  }

  const seen = new Set<string>()
  return matchedRanges
    .sort((a, b) => a.start - b.start)
    .flatMap((match) => {
      if (seen.has(match.userId)) return []
      seen.add(match.userId)
      return [match.userId]
    })
}
