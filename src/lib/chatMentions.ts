export type ChatMentionCandidate = {
  user_id: string | null
  full_name: string | null
  name: string
}

/**
 * Return only active mention candidates whose complete display-name token
 * appears in the message. A name inside an email or longer name is not a
 * mention. The database still performs the final channel-membership check.
 */
export function extractChatMentionUserIds(
  message: string,
  members: readonly ChatMentionCandidate[],
): string[] {
  const messageText = message.toLowerCase()
  const mentionedUserIds = new Set<string>()

  for (const member of members) {
    if (!member.user_id) continue

    const label = (member.full_name || member.name).trim().toLowerCase()
    if (!label) continue

    const mentionToken = `@${label}`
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

      if (startsAtBoundary && endsAtBoundary) {
        mentionedUserIds.add(member.user_id)
        break
      }

      mentionIndex = messageText.indexOf(mentionToken, mentionIndex + 1)
    }
  }

  return [...mentionedUserIds]
}
