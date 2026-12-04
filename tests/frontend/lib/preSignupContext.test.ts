import { describe, expect, it } from 'vitest'
import { mergePreSignupContext } from '../../../src/lib/preSignupContext'

describe('pre-signup context', () => {
  it('merges team size and first priority while preserving industry', () => {
    expect(mergePreSignupContext(
      { industry: 'professional_services', capturedAt: 'old' },
      { teamSize: '6-15', firstWin: 'sales' },
      '2026-12-04T12:00:00.000Z',
    )).toEqual({
      industry: 'professional_services',
      teamSize: '6-15',
      firstWin: 'sales',
      capturedAt: '2026-12-04T12:00:00.000Z',
    })
  })

  it('keeps existing optional context when the visitor skips the questions', () => {
    expect(mergePreSignupContext(
      { industry: 'services', teamSize: '1-5', firstWin: 'finance' },
      undefined,
      '2026-12-04T12:00:00.000Z',
    )).toEqual({
      industry: 'services',
      teamSize: '1-5',
      firstWin: 'finance',
      capturedAt: '2026-12-04T12:00:00.000Z',
    })
  })
})
