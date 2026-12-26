import { describe, expect, it } from 'vitest'
import { buildErrorAnalyticsMetadata, buildSearchAnalyticsMetadata } from '../../src/lib/analyticsPrivacy'

describe('analytics privacy metadata', () => {
  it('records search length and result count without storing the query', () => {
    const metadata = buildSearchAnalyticsMetadata('private customer name', 4)
    expect(metadata).toEqual({ queryLength: 21, resultsCount: 4 })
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
})
