import { describe, expect, it } from 'vitest'
import { buildErrorAnalyticsMetadata, buildSearchAnalyticsMetadata, sanitizeAnalyticsMetadata } from '../../src/lib/analyticsPrivacy'

describe('analytics privacy metadata', () => {
  it('records search length and result count without storing the query', () => {
    const metadata = buildSearchAnalyticsMetadata('private customer name', 4)
    expect(metadata).toEqual({ queryLength: 22, resultsCount: 4 })
    expect(metadata).not.toHaveProperty('query')
  })

  it('records an error type without message or stack contents', () => {
    const error = new Error('customer email is private@example.test')
    const metadata = buildErrorAnalyticsMetadata(error)
    expect(metadata).toEqual({ errorType: 'Error' })
    expect(metadata).not.toHaveProperty('message')
    expect(metadata).not.toHaveProperty('stack')
  })

  it('does not retain arbitrary string error content', () => {
    expect(buildErrorAnalyticsMetadata('private customer detail')).toEqual({ errorType: 'Error' })
  })
  it('removes sensitive keys and email values recursively while preserving safe metrics', () => {
    expect(sanitizeAnalyticsMetadata({
      query: 'private search',
      queryLength: 14,
      errorType: 'TypeError',
      customer_id: 'customer-123',
      nested: { email: 'private@example.test', state: 'active' },
      note: 'private conversation',
      resultsCount: 3,
    })).toEqual({
      queryLength: 14,
      errorType: 'TypeError',
      nested: { state: 'active' },
      resultsCount: 3,
    })
  })

  it('drops oversized free-form strings and non-finite numbers', () => {
    expect(sanitizeAnalyticsMetadata({
      detail: 'x'.repeat(300),
      duration: Number.NaN,
      count: 3,
    })).toEqual({ count: 3 })
  })

})
