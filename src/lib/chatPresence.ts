export type ChatPresenceMeta = {
  [key: string]: unknown
  is_typing?: boolean
  typing_at?: string
}

/**
 * Count remote Presence sessions without treating client metadata as identity.
 * A client can choose its own presence key and custom payload fields.
 */
export function summarizeChatPresenceSessions(
  presence: Record<string, readonly ChatPresenceMeta[]>,
  ownKey: string,
  now = Date.now(),
): { activeSessionCount: number; typingSessionCount: number } {
  const remoteSessions = Object.entries(presence).filter(([key]) => key !== ownKey)
  const typingSessionCount = remoteSessions.filter(([, metas]) =>
    metas.some((meta) => {
      if (meta.is_typing !== true || typeof meta.typing_at !== 'string') return false
      const timestamp = Date.parse(meta.typing_at)
      const age = now - timestamp
      return Number.isFinite(timestamp) && age >= 0 && age < 5000
    }),
  ).length

  return {
    activeSessionCount: remoteSessions.length,
    typingSessionCount,
  }
}
