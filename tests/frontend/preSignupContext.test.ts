import { describe, expect, it } from 'vitest'
import { mergePreSignupContext } from '../../src/lib/preSignupContext'

describe('mergePreSignupContext', () => {
  it('preserves discovery answers while adding signup business and profile details', () => {
    const existing = {
      industry: 'services',
      teamSize: '1-5',
      firstWin: 'sales',
      capturedAt: '2026-12-04T10:00:00.000Z',
    }

    expect(mergePreSignupContext(existing, {
      businessName: 'Avenize Test Services',
      fullName: 'Ada Example',
    })).toEqual({
      ...existing,
      businessName: 'Avenize Test Services',
      fullName: 'Ada Example',
    })
  })

  it('does not replace known values with blank updates', () => {
    const existing = { businessName: 'Avenize Test Services', fullName: 'Ada Example' }
    expect(mergePreSignupContext(existing, {
      businessName: '',
      fullName: undefined,
    })).toEqual({
      businessName: 'Avenize Test Services',
      fullName: 'Ada Example',
    })
  })
})
