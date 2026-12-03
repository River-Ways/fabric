export interface WelcomeEmailInput {
  businessId: string
  userId: string
  email: string | null
  fullName: string
  businessName: string
  appUrl: string
}

export interface WelcomeEmailArgs {
  p_business_id: string
  p_template: 'welcome'
  p_recipient: string
  p_data: {
    name: string
    name_html: string
    business_name: string
    business_name_html: string
    app_url: string
  }
  p_user_id: string
}

export type QueueWelcomeEmailRpc = (
  args: WelcomeEmailArgs,
) => Promise<{ data: unknown; error: unknown }>

export function escapeWelcomeEmailHtml(value: string): string {
  return value.replace(/[&<>"']/g, (character) => {
    const entities: Record<string, string> = {
      '&': '&amp;',
      '<': '&lt;',
      '>': '&gt;',
      '"': '&quot;',
      "'": '&#39;',
    }
    return entities[character]
  })
}

/** Build the authenticated, tenant-scoped arguments for queue_email. */
export function buildWelcomeEmailArgs(input: WelcomeEmailInput): WelcomeEmailArgs | null {
  const recipient = input.email?.trim()
  const businessName = input.businessName.trim()
  const name = input.fullName.trim() || recipient?.split('@')[0] || ''

  if (!input.businessId || !input.userId || !recipient || !businessName || !input.appUrl) {
    return null
  }

  return {
    p_business_id: input.businessId,
    p_template: 'welcome',
    p_recipient: recipient,
    p_data: {
      name,
      name_html: escapeWelcomeEmailHtml(name),
      business_name: businessName,
      business_name_html: escapeWelcomeEmailHtml(businessName),
      app_url: input.appUrl,
    },
    p_user_id: input.userId,
  }
}

/**
 * Queue one welcome event after successful workspace creation. Queue failures
 * are deliberately non-fatal to onboarding; delivery is handled asynchronously.
 */
export async function queueWelcomeEmail(
  input: WelcomeEmailInput,
  queue: QueueWelcomeEmailRpc,
): Promise<{ queued: boolean; eventId: string | null }> {
  const args = buildWelcomeEmailArgs(input)
  if (!args) return { queued: false, eventId: null }

  try {
    const { data, error } = await queue(args)
    if (error || typeof data !== 'string' || !data) {
      return { queued: false, eventId: null }
    }
    return { queued: true, eventId: data }
  } catch {
    return { queued: false, eventId: null }
  }
}
