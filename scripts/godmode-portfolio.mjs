#!/usr/bin/env node
/**
 * Avenize Godmode read-only GitHub portfolio collector.
 *
 * Reads open issues and pull requests plus check runs for PR head SHAs.
 * It does not read issue/PR bodies, comments, customer records or secrets.
 * It never writes to GitHub.
 */
import { writeFile } from 'node:fs/promises'

const API = 'https://api.github.com'
const repo = process.env.GITHUB_REPOSITORY || process.argv[2]
const token = process.env.GITHUB_TOKEN || process.env.GH_TOKEN
const perPage = 100
const maxPages = 5
const maxCheckRequests = 50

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

async function listAll(path) {
  const rows = []
  for (let page = 1; page <= maxPages; page += 1) {
    const batch = await github(`${path}${path.includes('?') ? '&' : '?'}per_page=${perPage}&page=${page}`)
    if (!Array.isArray(batch)) throw new Error(`Unexpected GitHub API response for ${path}`)
    rows.push(...batch)
    if (batch.length < perPage) break
  }
  return rows
}

function domainFromLabels(labels = []) {
  const values = labels.map((label) => typeof label === 'string' ? label : label.name || '')
  const known = ['customer-experience', 'security', 'privacy', 'reliability', 'performance', 'product', 'ai-automation', 'delivery']
  return known.filter((domain) => values.includes(domain))
}

function summarizeChecks(checkRuns) {
  const checks = checkRuns.map((check) => ({
    name: check.name,
    status: check.status,
    conclusion: check.conclusion || null,
    started_at: check.started_at || null,
    completed_at: check.completed_at || null,
    details_url: check.details_url || null,
  }))
  const pending = checks.filter((check) => check.status !== 'completed')
  const failed = checks.filter((check) => check.status === 'completed' && check.conclusion !== 'success' && check.conclusion !== 'neutral' && check.conclusion !== 'skipped')
  const unverified = checks.filter((check) => check.status === 'completed' && !['success', 'neutral'].includes(check.conclusion))
  const successful = checks.filter((check) => check.status === 'completed' && ['success', 'neutral'].includes(check.conclusion))
  let status = 'NOT VERIFIED'
  if (failed.length) status = 'FAIL'
  else if (pending.length) status = 'BLOCKED'
  else if (checks.length && unverified.length === 0 && successful.length === checks.length) status = 'PASS'
  return { status, total: checks.length, pending: pending.length, failed: failed.length, unverified: unverified.length, checks }
}

const [issues, pullRequests] = await Promise.all([
  listAll(`/repos/${repo}/issues?state=open`),
  listAll(`/repos/${repo}/pulls?state=open&sort=updated&direction=desc`),
])

const issueRows = issues
  .filter((item) => !item.pull_request)
  .map((item) => ({
    kind: 'issue',
    number: item.number,
    title: item.title,
    url: item.html_url,
    state: item.state,
    labels: (item.labels || []).map((label) => label.name).filter(Boolean),
    domains: domainFromLabels(item.labels),
    updated_at: item.updated_at,
    status: 'OPEN',
  }))

const prRows = []
for (const pr of pullRequests.slice(0, maxCheckRequests)) {
  let verification = { status: 'NOT VERIFIED', total: 0, pending: 0, failed: 0, checks: [] }
  let checkError = null
  try {
    const response = await github(`/repos/${repo}/commits/${pr.head.sha}/check-runs?per_page=100`)
    verification = summarizeChecks(response.check_runs || [])
  } catch (error) {
    checkError = error.message
  }
  prRows.push({
    kind: 'pull_request',
    number: pr.number,
    title: pr.title,
    url: pr.html_url,
    state: pr.state,
    draft: Boolean(pr.draft),
    labels: (pr.labels || []).map((label) => label.name).filter(Boolean),
    domains: domainFromLabels(pr.labels),
    updated_at: pr.updated_at,
    base_ref: pr.base.ref,
    base_sha: pr.base.sha,
    head_ref: pr.head.ref,
    head_sha: pr.head.sha,
    verification,
    check_error: checkError,
    completion: 'NOT VERIFIED',
  })
}

const report = {
  schema_version: 1,
  generated_at: new Date().toISOString(),
  repository: repo,
  mode: 'read-only',
  limits: { pages_per_collection: maxPages, pull_requests_with_checks: maxCheckRequests },
  summary: {
    open_issues: issueRows.length,
    open_pull_requests: prRows.length,
    checks_pass: prRows.filter((pr) => pr.verification.status === 'PASS').length,
    checks_fail: prRows.filter((pr) => pr.verification.status === 'FAIL').length,
    checks_blocked: prRows.filter((pr) => pr.verification.status === 'BLOCKED').length,
    checks_not_verified: prRows.filter((pr) => pr.verification.status === 'NOT VERIFIED').length,
    completion_claims: 0,
  },
  issues: issueRows,
  pull_requests: prRows,
}

const output = process.env.GODMODE_OUTPUT
if (output) await writeFile(output, `${JSON.stringify(report, null, 2)}\n`, { mode: 0o600 })
process.stdout.write(`${JSON.stringify(report, null, 2)}\n`)
