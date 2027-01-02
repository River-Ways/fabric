import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const mocks = vi.hoisted(() => ({
  invoke: vi.fn(),
  rpc: vi.fn(),
}))

vi.mock('../../../src/lib/supabase', () => ({
  supabase: {
    functions: { invoke: mocks.invoke },
    rpc: mocks.rpc,
  },
}))

import {
  checkAuthRateLimit,
  consumeAuthRateLimit,
  recordAuthFailure,
  resetAuthRateLimit,
} from '../../../src/lib/authSecurity'

const limits = { maxAttempts: 5, windowSeconds: 300, lockoutSeconds: 900 }

describe('trusted auth rate limiter', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    vi.spyOn(console, 'warn').mockImplementation(() => {})
  })

  afterEach(() => vi.restoreAllMocks())

  it('checks through the trusted edge function with normalized email and fixed action', async () => {
    mocks.invoke.mockResolvedValue({
      data: { allowed: true, attempts: 2, retryAfterSeconds: 0 },
      error: null,
    })
    await expect(checkAuthRateLimit(' OWNER@EXAMPLE.COM ', 'login', limits))
      .resolves.toEqual({ allowed: true, attempts: 2, retryAfterSeconds: 0 })
    expect(mocks.invoke).toHaveBeenCalledWith('auth-rate-limit', {
      body: { email: 'owner@example.com', action: 'login', operation: 'check' },
    })
  })

  it('fails closed when the edge function is unavailable', async () => {
    mocks.invoke.mockResolvedValue({ data: null, error: new Error('function unavailable') })
    await expect(checkAuthRateLimit('owner@example.com', 'login', limits))
      .resolves.toEqual({ allowed: false, attempts: -1, retryAfterSeconds: 60 })
  })

  it('fails closed when the edge function returns malformed data', async () => {
    mocks.invoke.mockResolvedValue({ data: { allowed: 'yes' }, error: null })
    await expect(checkAuthRateLimit('owner@example.com', 'signup', limits))
      .resolves.toEqual({ allowed: false, attempts: 0, retryAfterSeconds: 60 })
  })

  it('consumes successful signup and recovery attempts without clearing the bucket', async () => {
    mocks.invoke.mockResolvedValue({
      data: { allowed: true, attempts: 1, retryAfterSeconds: 0 },
      error: null,
    })
    await expect(consumeAuthRateLimit('owner@example.com', 'signup', limits))
      .resolves.toEqual({ allowed: true, attempts: 1, retryAfterSeconds: 0 })
    expect(mocks.invoke).toHaveBeenCalledWith('auth-rate-limit', {
      body: { email: 'owner@example.com', action: 'signup', operation: 'attempt' },
    })
  })

  it('records a failed attempt through the trusted edge function', async () => {
    mocks.invoke.mockResolvedValue({
      data: { allowed: false, attempts: 5, retryAfterSeconds: 900 },
      error: null,
    })
    await expect(recordAuthFailure('owner@example.com', 'login', limits))
      .resolves.toEqual({ allowed: false, attempts: 5, retryAfterSeconds: 900 })
    expect(mocks.invoke).toHaveBeenCalledWith('auth-rate-limit', {
      body: { email: 'owner@example.com', action: 'login', operation: 'failure' },
    })
  })

  it('clears the rate-limit buckets after successful authentication', async () => {
    mocks.invoke.mockResolvedValue({
      data: { allowed: true, attempts: 0, retryAfterSeconds: 0 },
      error: null,
    })
    await resetAuthRateLimit('owner@example.com', 'login')
    expect(mocks.invoke).toHaveBeenCalledWith('auth-rate-limit', {
      body: { email: 'owner@example.com', action: 'login', operation: 'success' },
    })
  })

  it('never calls the locked-down RPCs from the browser', async () => {
    mocks.invoke.mockResolvedValue({
      data: { allowed: true, attempts: 0, retryAfterSeconds: 0 },
      error: null,
    })
    await checkAuthRateLimit('owner@example.com', 'login', limits)
    expect(mocks.rpc).not.toHaveBeenCalled()
  })
})
