export type QueueOwnerWelcomeEmailRpc = () => Promise<{ data: unknown; error: unknown }>

/**
 * Queue the authenticated owner's welcome event through the narrow server RPC.
 * Identity, tenant, recipient, template and payload are all derived server-side.
 */
export async function queueWelcomeEmail(
  queue: QueueOwnerWelcomeEmailRpc,
): Promise<{ queued: boolean; eventId: string | null }> {
  try {
    const { data, error } = await queue()
    if (error || typeof data !== 'string' || !data) {
      return { queued: false, eventId: null }
    }
    return { queued: true, eventId: data }
  } catch {
    return { queued: false, eventId: null }
  }
}
