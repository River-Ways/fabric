import { describe, expect, it } from 'vitest'
import { getInitialBusinessName } from '../../../src/lib/onboardingPrefill'

describe('onboarding business-name recovery', () => {
  it('prefills the business name saved during email signup', () => {
    expect(getInitialBusinessName({ business_name: 'Avenize Services Ltd' })).toBe('Avenize Services Ltd')
  })

  it('trims whitespace from saved business names', () => {
    expect(getInitialBusinessName({ business_name: '  Avenize Services Ltd  ' })).toBe('Avenize Services Ltd')
  })

  it('returns an empty value for missing or malformed metadata', () => {
    expect(getInitialBusinessName(null)).toBe('')
    expect(getInitialBusinessName({ business_name: 42 })).toBe('')
  })
})
