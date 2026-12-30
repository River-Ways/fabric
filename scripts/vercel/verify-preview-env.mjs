#!/usr/bin/env node
/**
 * Verify that the Vercel project has the two isolated staging variables
 * assigned to Preview. Values are never requested, read, or printed.
 */
const token = process.env.VERCEL_TOKEN
const projectId = process.env.VERCEL_PROJECT_ID
const teamId = process.env.VERCEL_TEAM_ID

if (!token || !projectId || !teamId) {
  console.error('FAIL: VERCEL_TOKEN, VERCEL_PROJECT_ID and VERCEL_TEAM_ID are required.')
  process.exit(1)
}

const endpoint = new URL(`https://api.vercel.com/v10/projects/${encodeURIComponent(projectId)}/env`)
endpoint.searchParams.set('teamId', teamId)
endpoint.searchParams.set('target', 'preview')
endpoint.searchParams.set('limit', '100')

const response = await fetch(endpoint, {
  headers: { Authorization: `Bearer ${token}`, Accept: 'application/json' },
})
if (!response.ok) {
  console.error(`FAIL: Vercel environment metadata request returned HTTP ${response.status}.`)
  process.exit(1)
}

const payload = await response.json()
const envs = Array.isArray(payload.envs) ? payload.envs : []
const required = ['VITE_SUPABASE_URL', 'VITE_SUPABASE_ANON_KEY']
const branch = process.env.GITHUB_HEAD_REF || process.env.GITHUB_REF_NAME || ''
const ambiguous = required.filter((key) => {
  const candidates = envs.filter((entry) =>
    entry.key === key &&
    Array.isArray(entry.target) &&
    entry.target.includes('preview') &&
    !entry.target.includes('production') &&
    (!entry.gitBranch || entry.gitBranch === branch)
  )
  const branchSpecific = candidates.filter((entry) => entry.gitBranch === branch && branch)
  const generic = candidates.filter((entry) => !entry.gitBranch)
  const applicable = branchSpecific.length ? branchSpecific : generic
  return applicable.length !== 1 || !applicable[0]?.id
})

if (ambiguous.length) {
  console.error(`FAIL: Vercel Preview must contain exactly one applicable isolated entry per required variable; missing or ambiguous: ${ambiguous.join(', ')}.`)
  process.exit(1)
}

console.log('PASS: Vercel Preview contains both isolated Supabase variable entries. Values were not requested or exposed.')
