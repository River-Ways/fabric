#!/usr/bin/env node
/**
 * Vercel CLI needs a token that resolves to an authenticated user.
 * Project-scoped tokens can read project resources but cannot read user-level
 * resources, which causes the CLI's "User not found" failure.
 * Never print identity or token data in CI logs.
 */
const token = process.env.VERCEL_TOKEN

if (!token) {
  console.error('FAIL: VERCEL_TOKEN is required.')
  process.exit(1)
}

const response = await fetch('https://api.vercel.com/v2/user', {
  headers: { Authorization: `Bearer ${token}`, Accept: 'application/json' },
})

if (!response.ok) {
  console.error(
    `FAIL: Vercel authenticated-user lookup returned HTTP ${response.status}. ` +
    'Use a personal access token with Full Account or Apped team scope; ' +
    'a project-scoped token cannot satisfy the Vercel CLI user lookup. ' +
    'Replace the GitHub Actions VERCEL_TOKEN secret; never paste it into chat.',
  )
  process.exit(1)
}

const payload = await response.json()
if (!payload.user || typeof payload.user !== 'object') {
  console.error('FAIL: Vercel authenticated-user response did not contain a user object.')
  process.exit(1)
}

console.log('PASS: Vercel token resolves to an authenticated user. Identity details are intentionally not logged.')
