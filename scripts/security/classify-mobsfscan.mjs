#!/usr/bin/env node
import { readFileSync } from 'node:fs'

const reportPath = process.argv[2] || 'security-artifacts/mobsfscan.json'
const report = JSON.parse(readFileSync(reportPath, 'utf8'))
const results = report.results || {}
const expectedUiGateEvidence = {
  'src/components/PrivacyRetentionSection.tsx': [
    ['supabase/migrations/20260929082800_organization_retention_legal_hold_controls.sql', [
      'organization_retention_policy_admin',
      'organization_legal_holds_admin',
      'privacy_processing_runs_admin',
    ]],
    ['supabase/migrations/20260929084000_privacy_retention_rls_write_hardening.sql', [
      'organization_legal_holds_insert_admin',
      'organization_legal_holds_update_admin',
      'privacy_processing_runs_insert_admin',
    ]],
  ],
  'src/pages/AdminAnalytics.tsx': [
    ['supabase/migrations/998_create_all_missing_tables.sql', ['Admins can view business analytics']],
  ],
  'src/pages/Announcements.tsx': [
    ['supabase/migrations/039_operations_backbone.sql', [
      'Staff can view announcements',
      'Staff can create announcements',
      'Admins can manage all announcements',
    ]],
  ],
  'src/pages/AuditLog.tsx': [
    ['supabase/migrations/038_critical_infrastructure.sql', ['Admins can view audit logs']],
  ],
  'src/pages/ExpenseClaims.tsx': [
    ['supabase/migrations/039_operations_backbone.sql', [
      'Staff can view own expenses',
      'Staff can create own expenses',
      'Admins can manage all expenses',
    ]],
  ],
  'src/pages/LeaveManagement.tsx': [
    ['supabase/migrations/039_operations_backbone.sql', [
      'Staff can view own leave requests',
      'Staff can create leave requests',
      'Admins can manage all leave requests',
    ]],
  ],
}

// MobSF 1.2.0 does not resolve Gradle's targetSdkVersion and reports
// manifest-only task-hijacking findings even when the supported Android
// mitigations are present. Review only the exact launcher activity and only
// when both independent mitigations are proven in tracked source.
function reviewedTaskHijackingFalsePositive(rule) {
  if (!['android_task_hijacking1', 'android_task_hijacking2'].includes(rule)) return false
  const findings = results[rule]?.files || []
  if (findings.length !== 1 || findings[0].file_path !== 'android/app/src/main/AndroidManifest.xml') return false
  const expectedMatch = rule === 'android_task_hijacking1'
    ? 'launchMode=singleTask and targetSdk<28'
    : 'Activity exported, targetSdk<29 and launchMode != singleInstance or taskAffinity is not empty'
  if (findings[0].match_string !== expectedMatch) return false
  let manifest = ''
  let gradle = ''
  try {
    manifest = readFileSync('android/app/src/main/AndroidManifest.xml', 'utf8')
    gradle = readFileSync('android/variables.gradle', 'utf8')
  } catch {
    return false
  }
  const targetSdk = Number(gradle.match(/targetSdkVersion\s*=\s*(\d+)/)?.[1] || 0)
  const launcherActivity = manifest.match(/<activity\b[\s\S]*?android:name="\.MainActivity"[\s\S]*?>/)
  if (!launcherActivity) return false
  const activity = launcherActivity[0]
  const singleTask = /android:launchMode="singleTask"/.test(activity)
  const emptyAffinity = /android:taskAffinity=""/.test(activity)
  const exported = /android:exported="true"/.test(activity)
  return targetSdk >= 29 && singleTask && emptyAffinity && exported
}

const uiGateRule = results.js_client_side_auth_gate
const uiGateFindings = uiGateRule?.files || []
const actualUiCounts = Object.fromEntries(
  [...new Set(uiGateFindings.map((finding) => finding.file_path))].sort().map((path) => [
    path,
    uiGateFindings.filter((finding) => finding.file_path === path).length,
  ]),
)
const expectedUiCounts = {
  'src/components/PrivacyRetentionSection.tsx': 2,
  'src/pages/AdminAnalytics.tsx': 1,
  'src/pages/Announcements.tsx': 1,
  'src/pages/AuditLog.tsx': 1,
  'src/pages/ExpenseClaims.tsx': 1,
  'src/pages/LeaveManagement.tsx': 1,
}
const exactUiSet = JSON.stringify(actualUiCounts) === JSON.stringify(expectedUiCounts)
const failures = []
if (uiGateFindings.length && (!exactUiSet || uiGateRule?.metadata?.severity !== 'WARNING')) {
  failures.push('Client-side auth-gate findings differ from the explicitly reviewed WARNING-only UI/RLS-backed set.')
}

for (const [path, evidenceSets] of Object.entries(expectedUiGateEvidence)) {
  for (const [migration, policyNames] of evidenceSets) {
    let sql = ''
    try { sql = readFileSync(migration, 'utf8') } catch {
      failures.push(`Missing server-side authorization evidence: ${migration}`)
      continue
    }
    for (const policy of policyNames) {
      if (!sql.includes(policy)) failures.push(`${path}: missing RLS policy evidence '${policy}' in ${migration}`)
    }
  }
}

for (const [rule, value] of Object.entries(results)) {
  const files = value?.files || []
  if (files.length === 0) continue
  if (rule === 'js_client_side_auth_gate' && exactUiSet) continue
  if (reviewedTaskHijackingFalsePositive(rule)) {
    console.log(`MobSFscan: ${rule} is mitigated by targetSdkVersion >= 29 and an explicitly empty launcher taskAffinity.`)
    continue
  }
  failures.push(`Unreviewed MobSF finding: ${rule} (${files.length} file finding(s))`)
}

if (failures.length) {
  console.error('MobSFscan security classification failed:')
  for (const failure of failures) console.error(`- ${failure}`)
  process.exit(1)
}

if (uiGateFindings.length) {
  console.log(`MobSFscan: ${uiGateFindings.length} reviewed client-side presentation gates are backed by explicit server-side RLS policies. UI checks are not treated as authorization.`)
}
console.log('MobSFscan: no unreviewed findings. Raw scanner report remains attached as an artifact.')
