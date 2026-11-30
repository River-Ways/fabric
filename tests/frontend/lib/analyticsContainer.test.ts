import { describe, expect, it } from 'vitest'
import { getAvenizeGtmContainerId } from '../../../src/lib/analyticsContainer'

describe('Avenize GTM container routing', () => {
  it('uses the marketing container on the canonical marketing host', () => {
    expect(getAvenizeGtmContainerId('avenize.com')).toBe('GTM-KJT3DL6K')
    expect(getAvenizeGtmContainerId('www.avenize.com')).toBe('GTM-KJT3DL6K')
  })

  it('keeps the existing application container on the app host', () => {
    expect(getAvenizeGtmContainerId('app.avenize.com')).toBe('GTM-P5V9QWQX')
  })

  it('does not route local or unknown hosts into the marketing container', () => {
    expect(getAvenizeGtmContainerId('localhost')).toBe('GTM-P5V9QWQX')
    expect(getAvenizeGtmContainerId('example.com')).toBe('GTM-P5V9QWQX')
  })
})
