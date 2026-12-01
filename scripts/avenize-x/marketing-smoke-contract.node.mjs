import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'

const smoke = readFileSync(new URL('../../marketing-smoke.mjs', import.meta.url), 'utf8')
const landing = readFileSync(new URL('../../src/pages/LandingCanonical.tsx', import.meta.url), 'utf8')

test('marketing smoke targets the current canonical landing sections and headline', () => {
  assert.match(landing, /Your business is connected\.<br \/><em>Now make it clear\.<\/em>/)
  assert.match(smoke, /Your business is connected\\\.\\s\*Now make it clear\\\./)
  for (const section of ['#why', '#business', '#experience']) assert.ok(smoke.includes(section), `missing current landing section: ${section}`)
  assert.match(landing, /href=\"\/pricing\"/)
  assert.match(smoke, /a\[href=\"\/pricing\"\]/)
})

test('marketing smoke only follows the signup entry route and never submits user data', () => {
  assert.match(smoke, /new URL\(url\)\.pathname === '\/signup'/)
  assert.doesNotMatch(smoke, /You built the business|#stories|#capabilities|#pricing|marketing-onboarding|Continue to free setup/)
  assert.doesNotMatch(smoke, /\.(?:fill|check|selectOption|submit)\(/)
  assert.doesNotMatch(smoke, /supabase|fetch\(/i)
})
