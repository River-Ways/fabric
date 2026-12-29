#!/usr/bin/env node
/**
 * Pull only the two browser-safe Supabase values from the Vercel Preview
 * environment without invoking the Vercel CLI's user-identity lookup.
 *
 * This deliberately supports project-scoped tokens: all API requests are
 * constrained to the configured fabric project. Values are written only to
 * an ephemeral file (0600), never printed, uploaded, or committed.
 */
import fs from 'node:fs'
import path from 'node:path'

const token = process.env.VERCEL_TOKEN
const projectId = process.env.VERCEL_PROJECT_ID
const teamId = process.env.VERCEL_TEAM_ID
const branch = process.env.GITHUB_HEAD_REF || process.env.GITHUB_REF_NAME || ''
const outputPath = process.env.AVENIZE_PREVIEW_ENV_FILE ||
  path.join(process.env.RUNNER_TEMP || '/tmp', 'avenize-preview.env')

const required = ['VITE_SUPABASE_URL', 'VITE_SUPABASE_ANON_KEY']

if (!token || !projectId || !teamId) {
  console.error('FAIL: VERCEL_TOKEN, VERCEL_PROJECT_ID and VERCEL_TEAM_ID are required.')
  process.exit(1)
}

const endpoint = new URL(`https://api.vercel.com/v10/projects/${encodeURIComponent(projectId)}/env`)
endpoint.searchParams.set('teamId', teamId)
endpoint.searchParams.set('target', 'preview')
endpoint.searchParams.set('limit', '100')

const headers = { Authorization: `Bearer ${token}`, Accept: 'application/json' }
const listResponse = await fetch(endpoint, { headers })
if (!listResponse.ok) {
  console.error(`FAIL: Vercel Preview environment listing returned HTTP ${listResponse.status}.`)
  process.exit(1)
}

const payload = await listResponse.json()
const envs = Array.isArray(payload.envs) ? payload.envs : []
const selected = new Map()

for (const key of required) {
  const candidates = envs.filter((entry) =>
    entry.key === key &&
    Array.isArray(entry.target) &&
    entry.target.includes('preview') &&
    !entry.target.includes('production') &&
    (!entry.gitBranch || entry.gitBranch === branch)
  )
  const branchSpecific = candidates.filter((entry) => entry.gitBranch === branch && branch)
  const generic = candidates.filter((entry) => !entry.gitBranch)
  const preferred = branchSpecific.length ? branchSpecific : generic

  if (preferred.length !== 1 || !preferred[0].id) {
    console.error(`FAIL: Expected exactly one applicable Preview entry for ${key}; found ${preferred.length}.`)
    process.exit(1)
  }
  selected.set(key, preferred[0])
}

const values = new Map()
for (const [key, entry] of selected) {
  const valueUrl = new URL(
    `https://api.vercel.com/v1/projects/${encodeURIComponent(projectId)}/env/${encodeURIComponent(entry.id)}`
  )
  valueUrl.searchParams.set('teamId', teamId)
  const valueResponse = await fetch(valueUrl, { headers })
  if (!valueResponse.ok) {
    console.error(`FAIL: Vercel could not decrypt the Preview value for ${key} (HTTP ${valueResponse.status}).`)
    process.exit(1)
  }
  const valuePayload = await valueResponse.json()
  const value = typeof valuePayload.value === 'string'
    ? valuePayload.value
    : typeof valuePayload.env?.value === 'string'
      ? valuePayload.env.value
      : ''
  if (!value.trim()) {
    console.error(`FAIL: Vercel returned an empty Preview value for ${key}.`)
    process.exit(1)
  }
  values.set(key, value)
}

const url = values.get('VITE_SUPABASE_URL')
const key = values.get('VITE_SUPABASE_ANON_KEY')
if (!/^https:\/\/[a-z0-9]{15,}\.supabase\.co$/.test(url)) {
  console.error('FAIL: Vercel Preview VITE_SUPABASE_URL has an invalid Supabase project URL shape.')
  process.exit(1)
}
if (!(/^sb_(?:publishable|anon)_[A-Za-z0-9_-]{10,}$/.test(key) || /^eyJ[A-Za-z0-9_-]{20,}\./.test(key))) {
  console.error('FAIL: Vercel Preview VITE_SUPABASE_ANON_KEY has an invalid publishable/anon key shape.')
  process.exit(1)
}

fs.mkdirSync(path.dirname(outputPath), { recursive: true })
const body = required.map((name) => `${name}=${JSON.stringify(values.get(name))}`).join('\n') + '\n'
fs.writeFileSync(outputPath, body, { mode: 0o600 })
fs.chmodSync(outputPath, 0o600)
console.log('PASS: Retrieved only the two required Vercel Preview build variables into an ephemeral 0600 file. Values were not logged.')
