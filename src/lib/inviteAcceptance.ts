type InviteAcceptanceResult = {
  error: { message: string } | null
}

export type InviteAcceptanceClient = {
  rpc: (
    functionName: 'accept_invite',
    args: { p_token: string; p_staff_name: string },
  ) => PromiseLike<InviteAcceptanceResult>
}

export type InviteCallbackUser = {
  user_metadata?: {
    full_name?: unknown
    name?: unknown
  } | null
}

/**
 * Accept an email-confirmed invitation using the authenticated callback user.
 * Callers must complete the session exchange and MFA gate before invoking this.
 */
export async function acceptConfirmedInvite(
  client: InviteAcceptanceClient,
  token: string,
  user: InviteCallbackUser,
): Promise<InviteAcceptanceResult> {
  const metadata = user.user_metadata ?? {}
  const staffName = String(metadata.full_name || metadata.name || '')
  return await client.rpc('accept_invite', {
    p_token: token,
    p_staff_name: staffName,
  })
}
