#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const args = process.argv.slice(2)
const reportPath = args.find(arg => !arg.startsWith('--')) || '/tmp/avenize-npm-audit.json'
const failHigh = args.includes('--fail-high')
const report = JSON.parse(readFileSync(reportPath, 'utf8'))
const vulnerabilities = Object.entries(report.vulnerabilities || {}).map(([name, item]) => ({
  name,
  severity: item.severity,
  direct: item.isDirect,
  range: item.range,
  fixAvailable: item.fixAvailable,
  via: (item.via || []).map(advisory => typeof advisory === 'string'
    ? advisory
    : { title: advisory.title, url: advisory.url, range: advisory.range }),
}))
const counts = report.metadata?.vulnerabilities || {}
console.log('NPM_AUDIT_SUMMARY')
console.log(JSON.stringify({
  counts,
  high_or_critical: vulnerabilities.filter(item => ['high', 'critical'].includes(item.severity)),
}, null, 2))
if (failHigh && ((counts.high || 0) > 0 || (counts.critical || 0) > 0)) {
  console.error('High or critical npm advisories remain after the semver-safe audit fix.')
  process.exitCode = 1
}
