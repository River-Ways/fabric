export interface WelcomeEmailInput {
  businessId: string
  userId: string
  email: string | null
  fullName: string
  businessName: string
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

const APP_URL = 'https://app.avenize.com/app'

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

/** Build authenticated, tenant-scoped arguments for the canonical queue_email RPC. */
export function buildWelcomeEmailArgs(input: WelcomeEmailInput): WelcomeEmailArgs | null {
  const recipient = input.email?.trim()
  const businessName = input.businessName.trim()
  const name = input.fullName.trim() || recipient?.split('@')[0] || ''

  if (!input.businessId || !input.userId || !recipient || !recipient.includes('@') || !businessName) {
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
      app_url: APP_URL,
    },
    p_user_id: input.userId,
  }
}

/**
 * Queue one owner welcome event. Queue failures never undo a workspace
 * creation; actual provider delivery is asynchronous and separately observed.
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
