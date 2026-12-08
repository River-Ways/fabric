#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const reportPath = process.argv[2] || 'security-artifacts/mobsfscan.json'
let report
try {
  report = JSON.parse(readFileSync(reportPath, 'utf8'))
} catch (error) {
  console.error('SECURITY: MobSFscan report is missing or invalid: ' + (error instanceof Error ? error.message : String(error)))
  process.exit(2)
}

const findings = report.results && typeof report.results === 'object' ? report.results : {}
if (Array.isArray(report.errors) && report.errors.length > 0) {
  console.error('SECURITY: MobSFscan reported scanner errors: ' + report.errors.length)
  process.exit(1)
}
const manifest = readFileSync('android/app/src/main/AndroidManifest.xml', 'utf8')
const variables = readFileSync('android/variables.gradle', 'utf8')
const targetSdk = Number(variables.match(/targetSdkVersion\s*=\s*(\d+)/)?.[1] || 0)
const taskHijackingMitigated =
  targetSdk >= 29 &&
  /android:allowBackup="false"/.test(manifest) &&
  /android:taskAffinity=""/.test(manifest) &&
  /android:launchMode="singleTask"/.test(manifest)

const acceptedStaticFalsePositives = new Set()
if (taskHijackingMitigated) {
  acceptedStaticFalsePositives.add('android_task_hijacking1')
  acceptedStaticFalsePositives.add('android_task_hijacking2')
}

const blockers = []
const counts = {}
for (const [rule, finding] of Object.entries(findings)) {
  const severity = String(finding?.metadata?.severity || 'UNKNOWN').toUpperCase()
  counts[severity] = (counts[severity] || 0) + 1
  if (severity === 'ERROR' && !acceptedStaticFalsePositives.has(rule)) blockers.push(rule)
}

console.log('SECURITY: MobSFscan findings: ' + Object.entries(counts).map(([key, value]) => key + ': ' + value).join(', '))
if (acceptedStaticFalsePositives.size) {
  console.log('SECURITY: accepted only android_task_hijacking1/2 static false positives because targetSdk=' + targetSdk + ', allowBackup=false, taskAffinity empty, and Capacitor singleTask deep-link handling is preserved.')
}
if (blockers.length) {
  console.error('SECURITY: unwaived MobSF ERROR findings block this gate: ' + blockers.join(', '))
  process.exit(1)
}
console.log('SECURITY: MobSF ERROR gate passed; lower-severity findings remain visible in the uploaded report for remediation.')
