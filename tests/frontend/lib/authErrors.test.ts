import { describe, expect, it } from 'vitest'
import { getAuthErrorMessage } from '../../../src/lib/authErrors'

describe('getAuthErrorMessage', () => {
  const fallback = 'The request failed.'
  const network = 'Avenize could not be reached.'

  it.each([
    { name: 'AuthRetryableFetchError', message: 'Fetch failed' },
    { name: 'AuthApiError', message: 'Load failed' },
    { name: 'TypeError', message: 'Failed to fetch' },
    { name: 'Error', message: 'Network request timed out' },
  ])('maps transport failure $name to actionable copy', error => {
    expect(getAuthErrorMessage(error, fallback, network)).toBe(network)
  })

  it('preserves actionable Supabase validation messages', () => {
    expect(getAuthErrorMessage(
      { name: 'AuthApiError', message: 'Password should be at least 8 characters' },
      fallback,
      network,
    )).toBe('Password should be at least 8 characters')
  })

  it('uses fallback copy when an error has no message', () => {
    expect(getAuthErrorMessage({}, fallback, network)).toBe(fallback)
  })

  it('handles unknown thrown values safely', () => {
    expect(getAuthErrorMessage('offline', fallback, network)).toBe(fallback)
  })
})
