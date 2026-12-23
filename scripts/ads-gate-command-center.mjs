#!/usr/bin/env node
import { readFile } from 'node:fs/promises'
import { resolve } from 'node:path'

const args = process.argv.slice(2)
const command = args.find((arg) => !arg.startsWith('--')) ?? 'report'
const manifestArg = args.find((arg) => arg.startsWith('--manifest='))?.slice('--manifest='.length)
const manifestPath = resolve(manifestArg ?? 'docs/operations/ads-gate-work-packages.json')
const allowed = new Set(['UNVERIFIED', 'IN_PROGRESS', 'PASS', 'FAIL', 'BLOCKED', 'ACCEPTED_LIMITATION'])
const evidenceFields = ['commit_sha', 'tree_sha', 'command', 'result', 'artifact']

function assert(condition, message) {
  if (!condition) throw new Error(message)
}

function flatten(manifest) {
  return manifest.workstreams.flatMap((stream) =>
    stream.packages.map((pkg) => ({ ...pkg, workstream: stream.name, workstream_id: stream.id, priority: pkg.priority ?? stream.priority })),
  )
}

function validate(manifest) {
  assert(manifest.schema_version === 1, 'Unsupported manifest schema_version')
  assert(Array.isArray(manifest.workstreams) && manifest.workstreams.length > 0, 'workstreams must be a non-empty array')
  const ids = new Set()
  for (const stream of manifest.workstreams) {
    assert(stream.id && stream.name && Array.isArray(stream.packages), 'Each workstream needs id, name and packages')
    for (const pkg of stream.packages) {
      assert(pkg.id && pkg.name && pkg.acceptance, 'Each package needs id, name and acceptance')
      assert(!ids.has(pkg.id), 'Duplicate work-package id: ' + pkg.id)
      ids.add(pkg.id)
      assert(allowed.has(pkg.status), pkg.id + ': invalid status ' + pkg.status)
      if (pkg.status === 'PASS') {
        assert(pkg.evidence && typeof pkg.evidence === 'object', pkg.id + ': PASS requires evidence object')
        for (const field of evidenceFields) assert(typeof pkg.evidence[field] === 'string' && pkg.evidence[field].trim(), pkg.id + ': PASS missing evidence.' + field)
        assert(/^[0-9a-f]{40}$/i.test(pkg.evidence.commit_sha), pkg.id + ': evidence.commit_sha must be a full Git SHA')
        assert(/^[0-9a-f]{40}$/i.test(pkg.evidence.tree_sha), pkg.id + ': evidence.tree_sha must be a full Git tree SHA')
        assert(/^[0-9a-f]{40}$/i.test(manifest.release_candidate?.commit_sha ?? ''), 'Freeze release_candidate.commit_sha before recording PASS')
        assert(/^[0-9a-f]{40}$/i.test(manifest.release_candidate?.tree_sha ?? ''), 'Freeze release_candidate.tree_sha before recording PASS')
        assert(pkg.evidence.commit_sha.toLowerCase() === manifest.release_candidate.commit_sha.toLowerCase(), pkg.id + ': evidence commit does not match frozen release candidate')
        assert(pkg.evidence.tree_sha.toLowerCase() === manifest.release_candidate.tree_sha.toLowerCase(), pkg.id + ': evidence tree does not match frozen release candidate')
      }
      if (pkg.status === 'ACCEPTED_LIMITATION') {
        assert(pkg.risk_owner && pkg.expiry && pkg.acceptance_rationale, pkg.id + ': accepted limitation requires risk_owner, expiry and acceptance_rationale')
      }
    }
  }
  return [...ids]
}

function summarize(manifest) {
  const packages = flatten(manifest)
  const byStatus = Object.fromEntries([...allowed].map((status) => [status, packages.filter((pkg) => pkg.status === status).length]))
  const releaseBlockers = packages.filter((pkg) => ['P0', 'P1'].includes(pkg.priority) && pkg.status !== 'PASS')
  const certification = packages.filter((pkg) => pkg.id.startsWith('QA-'))
  const certificationReady = certification.length > 0 && certification.every((pkg) => pkg.status === 'PASS')
  const ownerAuthorization = packages.find((pkg) => pkg.id === 'QA-06')
  const yes = releaseBlockers.length === 0 && certificationReady && ownerAuthorization?.status === 'PASS'
  return { total: packages.length, byStatus, releaseBlockers, certificationReady, decision: yes ? 'ADS GATE YES' : 'NO-GO', packages }
}

function markdown(summary, manifest) {
  const lines = [
    '# ' + manifest.programme,
    '',
    '> This is a source-controlled execution register. Statuses are evidence claims, not task checkboxes. Never mark PASS without exact-candidate evidence.',
    '',
    '## Decision: ' + summary.decision,
    '',
    'Candidate commit: ' + (manifest.release_candidate?.commit_sha ?? 'NOT FROZEN'),
    'Candidate tree: ' + (manifest.release_candidate?.tree_sha ?? 'NOT FROZEN'),
    '',
    '| Total | PASS | IN_PROGRESS | UNVERIFIED | FAIL | BLOCKED | ACCEPTED_LIMITATION |',
    '|---:|---:|---:|---:|---:|---:|---:|',
    '| ' + summary.total + ' | ' + summary.byStatus.PASS + ' | ' + summary.byStatus.IN_PROGRESS + ' | ' + summary.byStatus.UNVERIFIED + ' | ' + summary.byStatus.FAIL + ' | ' + summary.byStatus.BLOCKED + ' | ' + summary.byStatus.ACCEPTED_LIMITATION + ' |',
    '',
    '## Work packages',
    '',
  ]
  for (const stream of manifest.workstreams) {
    lines.push('### ' + stream.id + ' — ' + stream.name + ' (' + stream.priority + ')', '')
    lines.push('| ID | Package | Status | Acceptance |', '|---|---|---|---|')
    for (const pkg of stream.packages) lines.push('| ' + pkg.id + ' | ' + pkg.name + ' | ' + pkg.status + ' | ' + pkg.acceptance.replaceAll('|', '\\|') + ' |')
    lines.push('')
  }
  lines.push('## Release blockers', '')
  if (summary.releaseBlockers.length) {
    for (const pkg of summary.releaseBlockers) lines.push('- **' + pkg.id + ' — ' + pkg.name + '** (' + pkg.priority + ', ' + pkg.status + '): ' + pkg.acceptance)
  } else lines.push('- None')
  lines.push('', '## Post-gate roadmap', '')
  for (const item of manifest.post_gate_roadmap ?? []) lines.push('- ' + item.id + ' — ' + item.name + ' (' + item.priority + ')')
  lines.push('', '## Evidence policy', '', '- Implemented, verified, deployed, independently reviewed and authorized are distinct states.', '- Production writes, migrations, deployments, merges, pushes, billing changes and live payment transactions require explicit owner authorization.', '- Payment verification is last and cannot be used to compensate for another failed gate.', '- Post-gate enhancements do not block the initial release unless they are advertised or required by a dependency.', '')
  return lines.join('\n')
}

try {
  const manifest = JSON.parse(await readFile(manifestPath, 'utf8'))
  validate(manifest)
  const summary = summarize(manifest)
  if (command === 'validate') {
    console.log(JSON.stringify({ valid: true, packages: summary.total, decision: summary.decision }, null, 2))
  } else if (command === 'json') {
    console.log(JSON.stringify({ decision: summary.decision, counts: summary.byStatus, blockers: summary.releaseBlockers.map(({ id, name, status, priority }) => ({ id, name, status, priority })) }, null, 2))
  } else if (command === 'report') {
    console.log(markdown(summary, manifest))
  } else {
    throw new Error('Usage: node scripts/ads-gate-command-center.mjs [report|json|validate] [--manifest=path]')
  }
  if (command !== 'validate' && summary.decision !== 'ADS GATE YES') process.exitCode = 2
} catch (error) {
  console.error('ADS GATE COMMAND CENTRE ERROR: ' + error.message)
  process.exitCode = 1
}
