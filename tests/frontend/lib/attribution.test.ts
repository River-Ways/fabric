import { describe, expect, it, beforeEach } from 'vitest'
import { captureAttribution, clearStoredAttribution, getStoredAttribution } from '../../../src/lib/attribution'

describe('discovery attribution first/last touch', () => {
  beforeEach(() => {
    clearStoredAttribution()
    window.history.replaceState({}, '', '/?utm_source=google&utm_medium=organic&utm_campaign=launch')
    Object.defineProperty(document, 'referrer', { configurable: true, value: 'https://www.google.com/search?q=avenize' })
  })

  it('stores the first discovery touch and does not lose it on later navigation', () => {
    captureAttribution()
    const first = getStoredAttribution()
    expect(first?.firstTouch.source).toBe('google')
    expect(first?.firstTouch.medium).toBe('organic')
    expect(first?.firstTouch.campaign).toBe('launch')

    window.history.replaceState({}, '', '/pricing?utm_source=g2&utm_medium=directory&utm_campaign=profile')
    Object.defineProperty(document, 'referrer', { configurable: true, value: 'https://www.g2.com/' })
    captureAttribution()

    const stored = getStoredAttribution()
    expect(stored?.firstTouch.source).toBe('google')
    expect(stored?.firstTouch.campaign).toBe('launch')
    expect(stored?.lastTouch.source).toBe('g2')
    expect(stored?.lastTouch.medium).toBe('directory')
    expect(stored?.lastTouch.campaign).toBe('profile')
  })

  it('classifies an AI referral when there is no UTM source', () => {
    window.history.replaceState({}, '', '/answers/what-is-avenize')
    Object.defineProperty(document, 'referrer', { configurable: true, value: 'https://chatgpt.com/' })
    captureAttribution()

    const stored = getStoredAttribution()
    expect(stored?.firstTouch.source).toBe('chatgpt')
    expect(stored?.firstTouch.medium).toBe('ai-citation')
    expect(stored?.firstTouch.landingPath).toBe('/answers/what-is-avenize')
  })
})
