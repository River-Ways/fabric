import { supabase } from './supabase'

/**
 * Accept an invite carried by the one-time email-confirmation callback URL.
 * The invite token is never copied into persistent browser storage.
 */
export async function acceptInviteAfterEmailConfirmation(token: string, staffName: string): Promise<void> {
  const normalizedToken = token.trim()
  if (!normalizedToken) throw new Error('Invitation token is missing.')

  const { error } = await supabase.rpc('accept_invite', {
    p_token: normalizedToken,
    p_staff_name: staffName.trim() || null,
  })
  if (error) throw error
}
