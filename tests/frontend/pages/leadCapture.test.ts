import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const source = readFileSync(join(process.cwd(), 'src/pages/LeadCapture.tsx'), 'utf8')

describe('public lead capture attribution', () => {
  it('captures and persists campaign source and click identifiers with the lead', () => {
    expect(source).toMatch(/captureAttribution\(\)/)
    expect(source).toMatch(/getStoredAttribution\(\)/)
    expect(source).toMatch(/utm_source: attribution\?\.source/)
    expect(source).toMatch(/utm_medium: attribution\?\.medium/)
    expect(source).toMatch(/utm_campaign: attribution\?\.campaign/)
    expect(source).toMatch(/landing_path: attribution\?\.landingPath/)
    expect(source).toMatch(/google: attribution\?\.gclid/)
    expect(source).toMatch(/meta: attribution\?\.fbclid/)
    expect(source).toMatch(/tiktok: attribution\?\.ttclid/)
    expect(source).toMatch(/microsoft: attribution\?\.msclkid/)
  })

  it('does not promise a follow-up deadline that has not been verified', () => {
    expect(source).not.toMatch(/contact you within 24 hours/i)
    expect(source).toMatch(/Your details have been saved/)
  })
})
