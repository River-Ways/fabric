#!/usr/bin/env node
/**
 * Create and verify a Vercel Preview deployment directly through the REST API.
 *
 * This intentionally avoids the Vercel CLI's user-level identity lookup so a
 * least-privilege project-scoped token can deploy only this project. Omitting
 * requestBody.target makes Vercel create a Preview deployment (never production).
 * The script fails closed if Vercel reports another target or commit.
 */
import fs from 'node:fs'

const token = process.env.VERCEL_TOKEN
const projectId = process.env.VERCEL_PROJECT_ID
const teamId = process.env.VERCEL_TEAM_ID
const repository = process.env.GITHUB_REPOSITORY || 'River-Ways/fabric'
const [org, repo] = repository.split('/')
const branch = process.env.GITHUB_HEAD_REF || process.env.GITHUB_REF_NAME || ''
const commitSha = process.env.AVENIZE_COMMIT_SHA || process.env.GITHUB_SHA || ''
const runId = process.env.GITHUB_RUN_ID || 'manual'
const timeoutMs = 20 * 60 * 1000
const pollMs = 10 * 1000

if (!token || !projectId || !teamId || !org || !repo || !branch || !/^[a-f0-9]{40}$/i.test(commitSha)) {
  console.error('FAIL: VERCEL_TOKEN, VERCEL_PROJECT_ID, VERCEL_TEAM_ID, GitHub repository, branch and full commit SHA are required.')
  process.exit(1)
}

const headers = {
  Authorization: `Bearer ${token}`,
  Accept: 'application/json',
  'Content-Type': 'application/json',
}
const base = 'https://api.vercel.com'

// Vercel treats the first deployment of a project as Production even when
// Preview is requested. Prove that this project already has a Production
// baseline before creating anything; fail closed if that proof is unavailable.
const baselineUrl = new URL(`${base}/v7/deployments`)
baselineUrl.searchParams.set('projectId', projectId)
baselineUrl.searchParams.set('target', 'production')
baselineUrl.searchParams.set('limit', '1')
baselineUrl.searchParams.set('teamId', teamId)
const baselineResponse = await fetch(baselineUrl, {
  headers: { Authorization: `Bearer ${token}`, Accept: 'application/json' },
})
if (!baselineResponse.ok) {
  console.error(`FAIL: Could not verify an existing Production baseline (HTTP ${baselineResponse.status}). No deployment was created.`)
  process.exit(1)
}
const baselinePayload = await baselineResponse.json()
const baselines = Array.isArray(baselinePayload.deployments) ? baselinePayload.deployments : []
if (!baselines.some((baseline) => baseline.projectId === projectId && baseline.target === 'production')) {
  console.error('BLOCKED: No existing Production deployment baseline was found. Refusing to create the first deployment because Vercel may classify it as Production.')
  process.exit(1)
}

const createUrl = new URL(`${base}/v13/deployments`)
createUrl.searchParams.set('teamId', teamId)

const requestBody = {
  name: 'fabric',
  project: projectId,
  gitSource: { type: 'github', org, repo, ref: branch, sha: commitSha },
  meta: {
    avenize_pr: process.env.GITHUB_EVENT_NUMBER || 'unknown',
    avenize_source: 'github_actions_preview',
    avenize_commit: commitSha,
    avenize_run_id: runId,
  },
  // target deliberately omitted: Vercel defaults this endpoint to Preview.
}

const createdResponse = await fetch(createUrl, {
  method: 'POST',
  headers,
  body: JSON.stringify(requestBody),
})
if (!createdResponse.ok) {
  const payload = await createdResponse.json().catch(() => ({}))
  const message = payload?.error?.message || payload?.message || 'Vercel rejected Preview deployment creation.'
  if (createdResponse.status === 402) {
    console.error('BLOCKED: Vercel Hobby deployment quota is exhausted. No paid upgrade or production fallback was attempted.')
  } else {
    console.error(`FAIL: Preview deployment creation returned HTTP ${createdResponse.status}: ${message}`)
  }
  process.exit(1)
}

const created = await createdResponse.json()
const deploymentId = created.id
if (!deploymentId || !created.url) {
  console.error('FAIL: Vercel did not return both a deployment ID and Preview URL.')
  process.exit(1)
}
if (created.target !== null) {
  console.error('FAIL: Vercel did not explicitly confirm a Preview target (target must be null). Refusing to continue.')
  process.exit(1)
}

const inspectUrl = new URL(`${base}/v13/deployments/${encodeURIComponent(deploymentId)}`)
inspectUrl.searchParams.set('teamId', teamId)
inspectUrl.searchParams.set('withGitRepoInfo', 'true')

const deadline = Date.now() + timeoutMs
let ready = false
let lastState = 'unknown'
while (Date.now() < deadline) {
  const response = await fetch(inspectUrl, { headers: { Authorization: `Bearer ${token}`, Accept: 'application/json' } })
  if (!response.ok) {
    console.error(`FAIL: Vercel deployment verification returned HTTP ${response.status}.`)
    process.exit(1)
  }
  const deployment = await response.json()
  lastState = deployment.readyState || deployment.status || 'unknown'

  if (deployment.target !== null) {
    console.error('FAIL: Vercel deployment metadata did not confirm Preview (target must be null).')
    process.exit(1)
  }
  if (deployment.projectId !== projectId) {
    console.error('FAIL: Vercel deployment project does not match the configured fabric project.')
    process.exit(1)
  }
  const deployedSha = deployment.gitSource?.sha || deployment.meta?.githubCommitSha || deployment.meta?.avenize_commit
  if (!deployedSha || deployedSha.toLowerCase() !== commitSha.toLowerCase()) {
    console.error('FAIL: Vercel deployment commit is missing or does not match the GitHub Actions commit.')
    process.exit(1)
  }

  if (lastState === 'READY') {
    ready = true
    break
  }
  if (['ERROR', 'CANCELED', 'BLOCKED'].includes(lastState)) {
    console.error(`FAIL: Vercel Preview deployment entered ${lastState}.`)
    process.exit(1)
  }
  await new Promise((resolve) => setTimeout(resolve, pollMs))
}

if (!ready) {
  console.error(`FAIL: Vercel Preview did not become READY within 20 minutes (last state: ${lastState}).`)
  process.exit(1)
}

const url = `https://${created.url.replace(/^https?:\\/\\//, '')}`
if (!url.endsWith('.vercel.app')) {
  console.error('FAIL: Vercel returned an unexpected Preview hostname.')
  process.exit(1)
}

if (process.env.GITHUB_OUTPUT) {
  fs.appendFileSync(process.env.GITHUB_OUTPUT, `url=${url}\n`)
}
if (process.env.GITHUB_STEP_SUMMARY) {
  fs.appendFileSync(
    process.env.GITHUB_STEP_SUMMARY,
    `## Avenize Vercel Preview\n\n${url}\n\nCommit: ${commitSha}\nTarget: Preview only. No production alias or promotion was requested.\n`,
  )
}
console.log(`PASS: Vercel Preview is READY for commit ${commitSha}. URL: ${url}`)
