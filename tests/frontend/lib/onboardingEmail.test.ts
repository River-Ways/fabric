import { describe, expect, it, vi } from 'vitest'
import { queueWelcomeEmail } from '../../../src/lib/onboardingEmail'

describe('customer welcome email queue', () => {
  it('calls only the narrow owner-welcome RPC and reports its event id', async () => {
    const queue = vi.fn().mockResolvedValue({ data: 'event-1', error: null })
    await expect(queueWelcomeEmail(queue)).resolves.toEqual({ queued: true, eventId: 'event-1' })
    expect(queue).toHaveBeenCalledOnce()
    expect(queue).toHaveBeenCalledWith()
  })

  it('fails safely when the server declines the event', async () => {
    const queue = vi.fn().mockResolvedValue({ data: null, error: null })
    await expect(queueWelcomeEmail(queue)).resolves.toEqual({ queued: false, eventId: null })
  })

  it('fails safely when the RPC rejects or throws', async () => {
    const rejected = vi.fn().mockResolvedValue({ data: null, error: new Error('queue unavailable') })
    const thrown = vi.fn().mockRejectedValue(new Error('network unavailable'))
    await expect(queueWelcomeEmail(rejected)).resolves.toEqual({ queued: false, eventId: null })
    await expect(queueWelcomeEmail(thrown)).resolves.toEqual({ queued: false, eventId: null })
  })
})
