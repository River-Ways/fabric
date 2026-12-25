export type InviteAcceptanceArgs = {
  p_token: string
  p_staff_name: string
}

export type InviteAcceptanceResult =
  | { ok: true }
  | { ok: false; reason: 'missing_token' | 'rpc_error'; message?: string }

type InviteRpc = (args: InviteAcceptanceArgs) => PromiseLike<{ error: { message: string } | null }>

/**
 * Accept an invitation carried by the one-time authenticated email callback.
 * The token is passed directly to the RPC and is never copied into browser
 * storage.
 */
export async function acceptInviteFromCallback(
  token: string,
  staffName: string,
  rpc: InviteRpc,
): Promise<InviteAcceptanceResult> {
  const normalizedToken = token.trim()
  if (!normalizedToken) return { ok: false, reason: 'missing_token' }

  const { error } = await rpc({
    p_token: normalizedToken,
    p_staff_name: staffName.trim(),
  })
  if (error) return { ok: false, reason: 'rpc_error', message: error.message }
  return { ok: true }
}
