import test from 'node:test'
import assert from 'node:assert/strict'
import { buildCampaignUrl, normalizeCampaignTag } from '../../scripts/growth-link.mjs'

test('builds a stable campaign URL and preserves non-tracking query values', () => {
  const result = new URL(buildCampaignUrl({
    url: 'https://avenize.com/answers/business-management-software-pricing-guide?view=compact&utm_source=old',
    source: 'LinkedIn',
    medium: 'Organic Social',
    campaign: '2027-01 Pricing Education',
    content: 'Carousel 01',
  }))

  assert.equal(result.origin, 'https://avenize.com')
  assert.equal(result.pathname, '/answers/business-management-software-pricing-guide')
  assert.equal(result.searchParams.get('view'), 'compact')
  assert.equal(result.searchParams.get('utm_source'), 'linkedin')
  assert.equal(result.searchParams.get('utm_medium'), 'organic-social')
  assert.equal(result.searchParams.get('utm_campaign'), '2027-01-pricing-education')
  assert.equal(result.searchParams.get('utm_content'), 'carousel-01')
  assert.equal(result.searchParams.has('utm_term'), false)
})

test('allows the canonical app host for signup journeys', () => {
  const result = new URL(buildCampaignUrl({
    url: 'https://app.avenize.com/signup',
    source: 'partner-network',
    medium: 'referral',
    campaign: 'partner-onboarding',
  }))
  assert.equal(result.hostname, 'app.avenize.com')
})

test('rejects non-Avenize hosts and insecure destinations', () => {
  const base = { source: 'linkedin', medium: 'organic-social', campaign: 'launch' }
  assert.throws(() => buildCampaignUrl({ ...base, url: 'https://example.com/pricing' }), /approved Avenize host/)
  assert.throws(() => buildCampaignUrl({ ...base, url: 'http://avenize.com/pricing' }), /HTTPS/)
  assert.throws(() => buildCampaignUrl({ ...base, url: 'https://avenize.com:8443/pricing' }), /standard HTTPS port/)
})

test('rejects sensitive destination query parameters', () => {
  assert.throws(() => buildCampaignUrl({
    url: 'https://avenize.com/signup?email=person%40example.com',
    source: 'linkedin',
    medium: 'organic-social',
    campaign: 'launch',
  }), /sensitive query parameter/)
  assert.throws(() => buildCampaignUrl({
    url: 'https://avenize.com/auth/callback?code=temporary',
    source: 'linkedin',
    medium: 'organic-social',
    campaign: 'launch',
  }), /sensitive query parameter/)
})

test('rejects personal information in campaign tags', () => {
  assert.throws(() => normalizeCampaignTag('person@example.com', 'source'), /personal information/)
  assert.throws(() => normalizeCampaignTag('+234 801 234 5678', 'campaign'), /personal information/)
})

test('rejects malformed and oversized tags', () => {
  assert.throws(() => normalizeCampaignTag('launch!'), /must use/)
  assert.throws(() => normalizeCampaignTag('a'.repeat(81)), /1–80/)
})

test('requires source, medium and campaign', () => {
  assert.throws(() => buildCampaignUrl({ url: 'https://avenize.com/pricing', source: '', medium: 'organic', campaign: 'launch' }), /source is required/)
})
