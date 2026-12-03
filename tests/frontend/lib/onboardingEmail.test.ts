import { describe, expect, it, vi } from 'vitest'
import { buildWelcomeEmailArgs, queueWelcomeEmail } from '../../../src/lib/onboardingEmail'

describe('customer welcome email queue', () => {
  const input = {
    businessId: 'business-1',
    userId: 'user-1',
    email: 'owner@example.com',
    fullName: 'Ada Okafor',
    businessName: 'Ada Services Ltd',
    appUrl: 'https://app.avenize.com/app',
  }

  it('builds the canonical tenant-scoped welcome email payload', () => {
    expect(buildWelcomeEmailArgs(input)).toEqual({
      p_business_id: 'business-1',
      p_template: 'welcome',
      p_recipient: 'owner@example.com',
      p_data: {
        product_name: 'Avenize',
        name: 'Ada Okafor',
        business_name: 'Ada Services Ltd',
        app_url: 'https://app.avenize.com/app',
      },
      p_user_id: 'user-1',
    })
  })

  it('does not queue a welcome email without a verified recipient address', () => {
    expect(buildWelcomeEmailArgs({ ...input, email: null })).toBeNull()
    expect(buildWelcomeEmailArgs({ ...input, email: '   ' })).toBeNull()
  })

  it('queues through the supplied RPC and reports the event id', async () => {
    const queue = vi.fn().mockResolvedValue({ data: 'event-1', error: null })

    await expect(queueWelcomeEmail(input, queue)).resolves.toEqual({
      queued: true,
      eventId: 'event-1',
    })
    expect(queue).toHaveBeenCalledWith(buildWelcomeEmailArgs(input))
  })

  it('fails safely when the email queue rejects the request', async () => {
    const queue = vi.fn().mockResolvedValue({ data: null, error: new Error('queue unavailable') })

    await expect(queueWelcomeEmail(input, queue)).resolves.toEqual({
      queued: false,
      eventId: null,
    })
  })
})
