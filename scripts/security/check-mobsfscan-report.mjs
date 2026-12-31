#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const reportPath = process.argv[2]
if (!reportPath) {
  console.error('Usage: node scripts/security/check-mobsfscan-report.mjs <mobsfscan.json>')
  process.exit(2)
}

let report
try {
  report = JSON.parse(readFileSync(reportPath, 'utf8'))
} catch (error) {
  console.error(`SECURITY: cannot parse MobSFscan report: ${error instanceof Error ? error.message : String(error)}`)
  process.exit(2)
}

if (!report || typeof report.results !== 'object' || report.results === null) {
  console.error('SECURITY: MobSFscan report has no results object; failing closed.')
  process.exit(2)
}

const blockers = []
const warnings = []
const manifest = readFileSync('android/app/src/main/AndroidManifest.xml', 'utf8')
const gradleVariables = readFileSync('android/variables.gradle', 'utf8')
const targetSdk = Number(gradleVariables.match(/targetSdkVersion\\s*=\\s*(\\d+)/)?.[1] ?? 0)
const taskHijackingMitigated =
  /android:taskAffinity\\s*=\\s*""/.test(manifest) && targetSdk >= 29

for (const [rule, finding] of Object.entries(report.results)) {
  const metadata = finding?.metadata ?? {}
  const severity = String(metadata.severity ?? 'UNKNOWN').toUpperCase()
  const cvss = Number(metadata.cvss ?? 0)
  const summary = { rule, severity, cvss: Number.isFinite(cvss) ? cvss : 0 }
  // MobSFscan 1.2.0 only parses the manifest and misreads the effective
  // target SDK from Gradle. Confirm both Android mitigations directly before
  // treating its two task-hijacking findings as remediated.
  if (rule.startsWith('android_task_hijacking') && taskHijackingMitigated) {
    warnings.push({ ...summary, severity: 'MITIGATED' })
  } else if (['ERROR', 'CRITICAL', 'HIGH'].includes(severity) || cvss >= 7) blockers.push(summary)
  else if (!['INFO'].includes(severity)) warnings.push(summary)
}

console.log(`MobSFscan findings: ${Object.keys(report.results).length}; warnings/mitigations retained: ${warnings.length}; blocking high-risk findings: ${blockers.length}; Android target SDK: ${targetSdk}`)
for (const finding of warnings) {
  console.warn(`WARN: ${finding.rule} (${finding.severity}, CVSS ${finding.cvss}) — see retained report for details`)
}
if (blockers.length) {
  console.error('SECURITY: high-risk mobile/source findings require remediation:')
  for (const finding of blockers) console.error(`- ${finding.rule} (${finding.severity}, CVSS ${finding.cvss})`)
  process.exit(1)
}
console.log('SECURITY: no ERROR/HIGH/CRITICAL or CVSS >= 7 MobSFscan findings.')
