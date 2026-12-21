import { describe, expect, it } from 'vitest'
import { resolveOnboardingGateView } from '../../../src/components/OnboardingGate'

const base = { identityChecked: true, identityError: false, hasIdentity: false }

describe('resolveOnboardingGateView', () => {
  it('waits while membership is still loading', () => {
    expect(resolveOnboardingGateView({ ...base, membership: 'loading', identityChecked: false })).toBe('loading')
  })

  it('waits for the identity check before deciding', () => {
    expect(resolveOnboardingGateView({ ...base, membership: 'onboarding_required', identityChecked: false })).toBe('loading')
  })

  it('sends an anonymous visitor to login', () => {
    expect(resolveOnboardingGateView({ ...base, membership: 'anonymous' })).toBe('login')
  })

  it('renders the wizard for a genuinely new account', () => {
    expect(resolveOnboardingGateView({ ...base, membership: 'onboarding_required' })).toBe('onboarding')
  })

  it('does not block a returning user who already has a business', () => {
    expect(resolveOnboardingGateView({ ...base, membership: 'onboarding_required', hasIdentity: true })).toBe('redirect_app')
  })

  it('sends an existing member straight to the app', () => {
    expect(resolveOnboardingGateView({ ...base, membership: 'member' })).toBe('redirect_app')
  })

  it('sends a deactivated account to the app, where it is handled', () => {
    expect(resolveOnboardingGateView({ ...base, membership: 'deactivated' })).toBe('redirect_app')
  })

  it('shows a recoverable error when membership failed to load', () => {
    expect(resolveOnboardingGateView({ ...base, membership: 'error' })).toBe('error')
  })

  it('refuses to offer the wizard when the identity lookup failed (bypass attempt)', () => {
    const view = resolveOnboardingGateView({ ...base, membership: 'onboarding_required', identityError: true })
    expect(view).toBe('error')
    expect(view).not.toBe('onboarding')
  })

  it('prefers the error state over an identity that resolved before the failure', () => {
    expect(
      resolveOnboardingGateView({ ...base, membership: 'onboarding_required', identityError: true, hasIdentity: true }),
    ).toBe('error')
  })
})
