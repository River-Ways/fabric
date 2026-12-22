// Negative controls for scripts/verify-build-env.mjs
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { spawnSync } from 'node:child_process'

const SCRIPT = 'scripts/verify-build-env.mjs'
const run = (env) => spawnSync('node', [SCRIPT], {
  encoding: 'utf8',
  env: { PATH: process.env.PATH, ...env },
})
const GOOD_URL = 'https://abcdefghijklmnopqrst.supabase.co'
const GOOD_KEY = 'sb_publishable_realvalue'

test('valid configuration passes', () => {
  const r = run({ VITE_SUPABASE_URL: GOOD_URL, VITE_SUPABASE_ANON_KEY: GOOD_KEY })
  assert.equal(r.status, 0, r.stderr)
})

test('missing configuration fails the build', () => {
  const r = run({})
  assert.equal(r.status, 1)
  assert.match(r.stderr, /VITE_SUPABASE_URL is not set/)
  assert.match(r.stderr, /VITE_SUPABASE_ANON_KEY is not set/)
})

test('placeholder configuration fails the build', () => {
  const r = run({
    VITE_SUPABASE_URL: 'https://placeholder.supabase.co',
    VITE_SUPABASE_ANON_KEY: 'placeholder-anon-key',
  })
  assert.equal(r.status, 1)
  assert.match(r.stderr, /placeholder value/)
})

test('malformed project URL fails the build', () => {
  const r = run({ VITE_SUPABASE_URL: 'https://example.com', VITE_SUPABASE_ANON_KEY: GOOD_KEY })
  assert.equal(r.status, 1)
  assert.match(r.stderr, /not a Supabase project URL/)
})

test('opt-in allows local work and says the artifact must not be deployed', () => {
  const r = run({ VITE_ALLOW_PLACEHOLDER_SUPABASE: '1' })
  assert.equal(r.status, 0)
  assert.match(r.stderr, /must never be deployed/)
})

test('opt-in does not suppress the warning about placeholders', () => {
  const r = run({
    VITE_ALLOW_PLACEHOLDER_SUPABASE: '1',
    VITE_SUPABASE_URL: 'https://placeholder.supabase.co',
    VITE_SUPABASE_ANON_KEY: 'placeholder-anon-key',
  })
  assert.equal(r.status, 0)
  assert.match(r.stderr, /placeholder value/)
})
