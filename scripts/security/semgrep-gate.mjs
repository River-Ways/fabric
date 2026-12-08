#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const reportPath = process.argv[2] || 'security-artifacts/semgrep.json'
let report
try {
  report = JSON.parse(readFileSync(reportPath, 'utf8'))
} catch (error) {
  console.error(`SECURITY: Semgrep report is missing or invalid: ${error instanceof Error ? error.message : String(error)}`)
  process.exit(2)
}

const findings = Array.isArray(report.results) ? report.results : []
const counts = findings.reduce((result, finding) => {
  const severity = String(finding?.extra?.severity || 'UNKNOWN').toUpperCase()
  result[severity] = (result[severity] || 0) + 1
  return result
}, {})
const blockers = findings.filter(finding => String(finding?.extra?.severity || '').toUpperCase() === 'ERROR')

console.log(`SECURITY: Semgrep scanned report contains ${findings.length} findings — ${Object.entries(counts).map(([key, value]) => `${key}: ${value}`).join(', ') || 'none'}.`)
if (blockers.length) {
  console.error(`SECURITY: ${blockers.length} ERROR-severity finding(s) block this gate:`)
  for (const finding of blockers) {
    const location = finding.path ? `${finding.path}:${finding.start?.line || '?'}` : 'unknown location'
    console.error(`- ${finding.check_id || 'unknown rule'} at ${location}`)
  }
  process.exit(1)
}
console.log('SECURITY: Semgrep ERROR-severity gate passed; lower-severity findings remain visible in the uploaded report for remediation.');
