#!/usr/bin/env node
/**
 * Avenize Godmode read-only GitHub portfolio collector.
 *
 * Reads open issues and pull requests plus check runs for PR head SHAs.
 * It does not read issue/PR bodies, comments, customer records or secrets.
 * It never writes to GitHub.
 */
import { writeFile } from 'node:fs/promises'
import { buildTopBlockers, classifyRunnerAllocation, domainFromLabels, priorityFromLabels, summarizeChecks, verifyCommitIdentity } from './godmode-portfolio-lib.mjs'

const API = 'https://api.github.com'
const repo = process.env.GITHUB_REPOSITORY || process.argv[2]
const token = process.env.GITHUB_TOKEN || process.env.GH_TOKEN
const perPage = 100
const maxPages = 5
const maxCheckRequests = 50
const maxRunnerInvestigations = 10
let runnerInvestigations = 0

if (!repo || !/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(repo)) {
  console.error('Usage: GITHUB_REPOSITORY=owner/repo GITHUB_TOKEN=... node scripts/godmode-portfolio.mjs')
  process.exit(2)
}
if (!token) {
  console.error('GITHUB_TOKEN or GH_TOKEN is required. Use a read-only token.')
  process.exit(2)
}

async function github(path) {
  const response = await fetch(`${API}${path}`, {
    headers: {
      accept: 'application/vnd.github+json',
      authorization: `Bearer ${token}`,
      'x-github-api-version': '2022-11-28',
      'user-agent': 'avenize-godmode-read-only-collector',
    },
  })
  if (!response.ok) {
    const detail = (await response.text()).slice(0, 500)
    throw new Error(`GitHub API ${response.status} for ${path}: ${detail}`)
  }
  return response.json()
}

function labelsOf(item) {
  if (!Array.isArray(item?.labels)) return []
  return item.labels
    .map((label) => typeof label === 'string' ? label : typeof label?.name === 'string' ? label.name : '')
    .filter(Boolean)
}

function validSha(value) {
  return typeof value === 'string' && /^[a-f0-9]{40}$/i.test(value)
}

async function listAll(path) {
  const rows = []
  let truncated = false
  for (let page = 1; page <= maxPages; page += 1) {
    const batch = await github(`${path}${path.includes('?') ? '&' : '?'}per_page=${perPage}&page=${page}`)
    if (!Array.isArray(batch)) throw new Error(`Unexpected GitHub API response for ${path}`)
    rows.push(...batch)
    if (batch.length < perPage) break
    if (page === maxPages) truncated = true
  }
  return { rows, truncated }
}

async function listCheckRuns(path) {
  const rows = []
  let totalCount = null
  for (let page = 1; page <= maxPages; page += 1) {
    const response = await github(`${path}&per_page=${perPage}&page=${page}`)
    if (!response || !Array.isArray(response.check_runs) || !Number.isInteger(response.total_count)) {
      throw new Error('Unexpected GitHub check-runs response')
    }
    totalCount = response.total_count
    rows.push(...response.check_runs)
    if (rows.length >= totalCount) break
  }
  return { rows, truncated: totalCount !== null && rows.length < totalCount, totalCount }
}

async function hasRunnerAllocationFailure(headSha) {
  if (runnerInvestigations >= maxRunnerInvestigations) return { blocked: false, inspected: false }
  runnerInvestigations += 1
  const runsResponse = await github(`/repos/${repo}/actions/runs?head_sha=${headSha}&per_page=10&page=1`)
  if (!runsResponse || !Array.isArray(runsResponse.workflow_runs)) {
    throw new Error('Unexpected GitHub workflow-runs response')
  }
  for (const run of runsResponse.workflow_runs) {
    if (run.conclusion !== 'failure' || !Number.isInteger(run.id)) continue
    if (run.head_sha !== headSha) continue
    const jobsResponse = await github(`/repos/${repo}/actions/runs/${run.id}/jobs?per_page=100&page=1`)
    if (!jobsResponse || !Array.isArray(jobsResponse.jobs)) {
      throw new Error('Unexpected GitHub workflow-jobs response')
    }
    if (classifyRunnerAllocation(jobsResponse.jobs) === 'BLOCKED') {
      return { blocked: true, inspected: true, run_id: run.id, run_url: run.html_url }
    }
  }
  return { blocked: false, inspected: true }
}



const [issueCollection, prCollection] = await Promise.all([
  listAll(`/repos/${repo}/issues?state=open`),
  listAll(`/repos/${repo}/pulls?state=open&sort=updated&direction=desc`),
])
const issues = issueCollection.rows.filter((item) => item && typeof item === 'object' && !Array.isArray(item))
const rawPullRequests = prCollection.rows
const pullRequests = rawPullRequests.filter((item) => item && typeof item === 'object' && validSha(item.head?.sha) && validSha(item.base?.sha))
const invalidPullRequests = rawPullRequests.length - pullRequests.length

const issueRows = issues
  .filter((item) => !item.pull_request)
  .map((item) => ({
    kind: 'issue',
    number: item.number,
    title: item.title,
    url: item.html_url,
    state: item.state,
    labels: labelsOf(item),
    domains: domainFromLabels(labelsOf(item)),
    priority: priorityFromLabels(labelsOf(item)),
    updated_at: item.updated_at,
    status: 'OPEN',
  }))

const prRows = []
for (const pr of pullRequests.slice(0, maxCheckRequests)) {
  let verification = { status: 'NOT VERIFIED', total: 0, pending: 0, failed: 0, checks: [] }
  let checkError = null
  let runnerEvidence = { blocked: false, inspected: false }
  let headCommitIdentity = { valid: false, reason: 'not inspected', commit_sha: null, tree_sha: null }
  let baseCommitIdentity = { valid: false, reason: 'not inspected', commit_sha: null, tree_sha: null }
  try {
    const [headCommit, baseCommit] = await Promise.all([
      github(`/repos/${repo}/commits/${pr.head.sha}`),
      github(`/repos/${repo}/commits/${pr.base.sha}`),
    ])
    headCommitIdentity = verifyCommitIdentity(pr.head.sha, headCommit)
    baseCommitIdentity = verifyCommitIdentity(pr.base.sha, baseCommit)
    if (!headCommitIdentity.valid || !baseCommitIdentity.valid) {
      throw new Error('Commit or tree identity did not match the pull request refs')
    }
    const checkCollection = await listCheckRuns(`/repos/${repo}/commits/${pr.head.sha}/check-runs?`)
    verification = summarizeChecks(checkCollection.rows, { truncated: checkCollection.truncated, expectedSha: pr.head.sha })
    verification.total_available = checkCollection.totalCount
    if (verification.status === 'FAIL' && runnerInvestigations < maxRunnerInvestigations) {
      try {
        runnerEvidence = await hasRunnerAllocationFailure(pr.head.sha)
        if (runnerEvidence.blocked) verification.status = 'BLOCKED'
      } catch (runnerError) {
        checkError = runnerError instanceof Error ? runnerError.message.slice(0, 300) : 'Unknown runner evidence error'
      }
    }
  } catch (error) {
    checkError = error instanceof Error ? error.message.slice(0, 300) : 'Unknown check retrieval error'
  }
  prRows.push({
    kind: 'pull_request',
    number: pr.number,
    title: pr.title,
    url: pr.html_url,
    state: pr.state,
    draft: Boolean(pr.draft),
    labels: labelsOf(pr),
    domains: domainFromLabels(labelsOf(pr)),
    priority: priorityFromLabels(labelsOf(pr)),
    updated_at: pr.updated_at,
    base_ref: pr.base.ref,
    base_sha: pr.base.sha,
    head_ref: pr.head.ref,
    head_sha: pr.head.sha,
    head_tree_sha: headCommitIdentity.tree_sha,
    base_commit_identity: baseCommitIdentity,
    head_commit_identity: headCommitIdentity,
    verification,
    check_error: checkError,
    runner_evidence: runnerEvidence,
    completion: 'NOT VERIFIED',
  })
}

const topBlockers = buildTopBlockers(issueRows, prRows)

const report = {
  schema_version: 1,
  generated_at: new Date().toISOString(),
  repository: repo,
  mode: 'read-only',
  limits: { pages_per_collection: maxPages, pull_requests_with_checks: maxCheckRequests, runner_investigations: maxRunnerInvestigations },
  coverage: {
    issues_truncated: issueCollection.truncated,
    pull_requests_truncated: prCollection.truncated,
    pull_request_checks_truncated: pullRequests.length > maxCheckRequests,
  },
  summary: {
    open_issues: issueRows.length,
    open_pull_requests: prRows.length,
    invalid_pull_requests: invalidPullRequests,
    top_blockers: topBlockers.length,
    checks_pass: prRows.filter((pr) => pr.verification.status === 'PASS').length,
    checks_fail: prRows.filter((pr) => pr.verification.status === 'FAIL').length,
    checks_blocked: prRows.filter((pr) => pr.verification.status === 'BLOCKED').length,
    checks_not_verified: prRows.filter((pr) => pr.verification.status === 'NOT VERIFIED').length,
    completion_claims: 0,
  },
  top_blockers: topBlockers,
  issues: issueRows,
  pull_requests: prRows,
}

const output = process.env.GODMODE_OUTPUT
if (output) await writeFile(output, `${JSON.stringify(report, null, 2)}\n`, { mode: 0o600 })
process.stdout.write(`${JSON.stringify(report, null, 2)}\n`)
