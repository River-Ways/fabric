import { describe, expect, it } from 'vitest'
import { resolveLeadCaptureSource } from '../../../src/lib/crm'

describe('resolveLeadCaptureSource', () => {
  it('preserves known source labels including the contact form', () => {
    expect(resolveLeadCaptureSource('contact')).toBe('contact')
    expect(resolveLeadCaptureSource('referral')).toBe('referral')
  })

  it('defaults missing or untrusted route values to website', () => {
    expect(resolveLeadCaptureSource(undefined)).toBe('website')
    expect(resolveLeadCaptureSource('unknown-source')).toBe('website')
    expect(resolveLeadCaptureSource('../admin')).toBe('website')
  })
})
