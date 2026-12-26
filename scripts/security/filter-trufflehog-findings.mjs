#!/usr/bin/env node
import { readFileSync, writeFileSync } from 'node:fs'

const input = process.argv[2]
const selfTest = process.argv[2] === '--self-test'
const allowlist = JSON.parse(readFileSync('security/trufflehog-reviewed-findings.json', 'utf8'))

function key(finding) {
  const git = finding?.SourceMetadata?.Data?.Git ?? {}
  return [finding?.DetectorName ?? '', git.commit ?? '', git.file ?? '', String(git.line ?? '')].join('|')
}

const reviewed = new Map(allowlist.findings.map((entry) => [
  [entry.detector, entry.commit, entry.file, String(entry.line)].join('|'),
  entry.reason,
]))

function isReviewed(finding) {
  return finding?.Verified !== true && reviewed.has(key(finding))
}

if (selfTest) {
  const base = { DetectorName: 'Postgres', Verified: false, SourceMetadata: { Data: { Git: {
    commit: 'fixture-commit', file: 'tests/fixture.sql', line: 7,
  } } } }
  const local = new Map([['Postgres|fixture-commit|tests/fixture.sql|7', 'fixture only']])
  const check = (finding) => finding?.Verified !== true && local.has(key(finding))
  if (!check(base) || check({ ...base, Verified: true }) || check({ ...base, SourceMetadata: { Data: { Git: { commit: 'other', file: 'tests/fixture.sql', line: 7 } } } })) {
    throw new Error('TruffleHog filter self-test failed')
  }
  process.stdout.write('TruffleHog exact-match filter self-test passed\\n')
  process.exit(0)
}

if (!input) {
  process.stderr.write('Usage: node scripts/security/filter-trufflehog-findings.mjs <metadata-jsonl>\\n')
  process.exit(2)
}
const lines = readFileSync(input, 'utf8').split(/\\r?\\n/).filter(Boolean)
const findings = lines.map((line) => JSON.parse(line))
const suppressed = []
const unresolved = []
for (const finding of findings) {
  if (isReviewed(finding)) {
    const git = finding.SourceMetadata?.Data?.Git ?? {}
    suppressed.push({
      detector: finding.DetectorName,
      commit: git.commit,
      file: git.file,
      line: git.line,
      reason: reviewed.get(key(finding)),
    })
  } else {
    unresolved.push(finding)
  }
}
writeFileSync('security-artifacts/trufflehog-unreviewed.jsonl', unresolved.map((x) => JSON.stringify(x)).join('\\n') + (unresolved.length ? '\\n' : ''))
writeFileSync('security-artifacts/trufflehog-summary.json', JSON.stringify({
  scanned_findings: findings.length,
  reviewed_historical_fixtures: suppressed.length,
  unresolved_findings: unresolved.length,
  policy: 'Only exact detector/commit/file/line matches are suppressed; verified or new findings block.',
  suppressed,
}, null, 2) + '\\n')
process.stdout.write(`TruffleHog: ${findings.length} findings; ${suppressed.length} exact reviewed historical fixtures; ${unresolved.length} unresolved.\\n`)
if (unresolved.length) process.exit(1)
