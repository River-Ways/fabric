import { describe, expect, it, vi } from 'vitest'
import { buildWelcomeEmailArgs, escapeWelcomeEmailHtml, queueWelcomeEmail } from '../../../src/lib/onboardingEmail'

describe('customer welcome email queue', () => {
  const input = {
    businessId: 'business-1',
    userId: 'user-1',
    email: 'owner@example.com',
    fullName: 'Ada Okafor',
    businessName: 'Ada Services Ltd',
  }

  it('builds the canonical tenant-scoped welcome email payload', () => {
    expect(buildWelcomeEmailArgs(input)).toEqual({
      p_business_id: 'business-1',
      p_template: 'welcome',
      p_recipient: 'owner@example.com',
      p_data: {
        name: 'Ada Okafor',
        name_html: 'Ada Okafor',
        business_name: 'Ada Services Ltd',
        business_name_html: 'Ada Services Ltd',
        app_url: 'https://app.avenize.com/app',
      },
      p_user_id: 'user-1',
    })
  })

  it('does not queue when identity, tenant, or recipient data is missing', () => {
    expect(buildWelcomeEmailArgs({ ...input, email: null })).toBeNull()
    expect(buildWelcomeEmailArgs({ ...input, email: '   ' })).toBeNull()
    expect(buildWelcomeEmailArgs({ ...input, businessId: '' })).toBeNull()
    expect(buildWelcomeEmailArgs({ ...input, userId: '' })).toBeNull()
  })

  it('escapes user-controlled values before inserting them into HTML templates', () => {
    expect(escapeWelcomeEmailHtml(`<Ada & "Co">' `)).toBe('&lt;Ada &amp; &quot;Co&quot;&gt;&#39; ')
    const args = buildWelcomeEmailArgs({ ...input, businessName: '<script>alert(1)</script>' })
    expect(args?.p_data.business_name_html).toBe('&lt;script&gt;alert(1)&lt;/script&gt;')
    expect(args?.p_data.app_url).toBe('https://app.avenize.com/app')
  })

  it('queues through the supplied RPC and reports the event id', async () => {
    const queue = vi.fn().mockResolvedValue({ data: 'event-1', error: null })
    await expect(queueWelcomeEmail(input, queue)).resolves.toEqual({ queued: true, eventId: 'event-1' })
    expect(queue).toHaveBeenCalledWith(buildWelcomeEmailArgs(input))
  })

  it('fails safely when the email queue rejects the request', async () => {
    const queue = vi.fn().mockResolvedValue({ data: null, error: new Error('queue unavailable') })
    await expect(queueWelcomeEmail(input, queue)).resolves.toEqual({ queued: false, eventId: null })
  })
})
