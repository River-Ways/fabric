import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const reportPath = process.argv[2]
if (!reportPath) {
  console.error('Usage: node scripts/security/verify-mobsfscan.mjs <report.json>')
  process.exit(2)
}

const read = (path) => readFileSync(resolve(process.cwd(), path), 'utf8')
const report = JSON.parse(readFileSync(resolve(process.cwd(), reportPath), 'utf8'))
const results = report.results ?? {}
const failures = []
const accepted = []
let informational = 0

const normalizePath = (value) => String(value ?? '').replaceAll('\\', '/')
const filePaths = (finding) => [...new Set((finding.files ?? []).map((file) => normalizePath(file.file_path)))]
const fileMatches = (finding) => (finding.files ?? []).map((file) => ({
  path: normalizePath(file.file_path),
  match: String(file.match_string ?? ''),
}))

const manifest = read('android/app/src/main/AndroidManifest.xml')
const androidVars = read('android/variables.gradle')
const androidBoundaryTest = read('tests/security/android-deep-link-boundary.test.ts')
const visitStorageTest = read('tests/frontend/lib/analyticsVisitStorage.test.ts')
const tracker = read('src/lib/eventTracker.ts')

const privacyPage = read('src/components/PrivacyRetentionSection.tsx')
const privacyControls = read('supabase/migrations/20260929082800_organization_retention_legal_hold_controls.sql')
const privacyRls = read('supabase/migrations/20260929084000_privacy_retention_rls_write_hardening.sql')
const analyticsPage = read('src/pages/AdminAnalytics.tsx')
const analyticsLib = read('src/lib/eventTracker.ts')
const analyticsRls = read('supabase/migrations/20261119220000_harden_beta_feedback_analytics_tenant_scope.sql')
const announcementPage = read('src/pages/Announcements.tsx')
const announcementRls = read('supabase/migrations/20261230120000_announcement_admin_write_boundary.sql')
const rlsAttackSuite = read('tests/database/04_rls_attack_suite.sql')
const auditPage = read('src/pages/AuditLog.tsx')
const auditRls = read('supabase/migrations/012_custom_branding.sql')
const expensePage = read('src/pages/ExpenseClaims.tsx')
const leavePage = read('src/pages/LeaveManagement.tsx')
const operationsRls = read('supabase/migrations/039_operations_backbone.sql')
const expenseRpc = read('supabase/migrations/20260914170149_security_harden_authenticated_finance_and_assignment_boundaries_v1.sql')
const leaveRpc = read('supabase/migrations/20260914174507_security_harden_untrusted_internal_sinks_v1.sql')

const roleGateExpectedMatches = {
  'src/components/PrivacyRetentionSection.tsx': ['if (!isAdmin) return null', 'if (!staff?.business_id || !isAdmin) return'],
  'src/pages/AdminAnalytics.tsx': ['if (!isAdmin) {'],
  'src/pages/Announcements.tsx': ['if (isAdmin) {'],
  'src/pages/AuditLog.tsx': ['if (!isAdmin) {'],
  'src/pages/ExpenseClaims.tsx': ['if (isAdmin) {'],
  'src/pages/LeaveManagement.tsx': ['if (isAdmin) {'],
}

const roleGateProofs = {
  'src/components/PrivacyRetentionSection.tsx': () =>
    privacyPage.includes('organization_retention') &&
    privacyControls.includes('group_owner') &&
    privacyControls.includes('group_admin') &&
    privacyRls.includes('group_owner') &&
    privacyRls.includes('group_admin'),
  'src/pages/AdminAnalytics.tsx': () =>
    analyticsPage.includes('getAdminAnalytics') &&
    analyticsLib.includes("from('analytics_events')") &&
    analyticsRls.includes('analytics_events_select_same_business_admin') &&
    /role\s+IN\s*\(\s*'owner'\s*,\s*'admin'\s*\)/.test(analyticsRls),
  'src/pages/Announcements.tsx': () =>
    announcementPage.includes('announcements') &&
    announcementRls.includes('can_manage_announcements') &&
    announcementRls.includes("role IN ('owner', 'admin')") &&
    announcementRls.includes('announcements_owner_admin_insert') &&
    announcementRls.includes('announcements_owner_admin_update') &&
    announcementRls.includes('announcements_owner_admin_delete') &&
    rlsAttackSuite.includes('TEST GROUP 0B') &&
    rlsAttackSuite.includes('ordinary staff created an announcement'),
  'src/pages/AuditLog.tsx': () =>
    auditPage.includes('audit_logs') &&
    auditRls.includes('Audit view') &&
    auditRls.includes('ON audit_logs FOR SELECT') &&
    /role\s+IN\s*\(\s*'owner'\s*,\s*'manager'\s*\)/.test(auditRls),
  'src/pages/ExpenseClaims.tsx': () =>
    expensePage.includes('expense_claims') &&
    operationsRls.includes('Admins can manage all expenses') &&
    expenseRpc.includes('approve_expense_claim') &&
    expenseRpc.includes("'manager'"),
  'src/pages/LeaveManagement.tsx': () =>
    leavePage.includes('leave_requests') &&
    operationsRls.includes('Admins can manage all leave requests') &&
    leaveRpc.includes('approve_leave_request') &&
    leaveRpc.includes("'manager'"),
}

const allowedRules = {
  android_task_hijacking1: {
    paths: ['android/app/src/main/AndroidManifest.xml'],
    verify: (_paths, finding) => fileMatches(finding).every(({ match }) => match.includes('launchMode=singleTask and targetSdk<28')) &&
      androidVars.includes('targetSdkVersion = 36') &&
      manifest.includes('android:taskAffinity=""') &&
      manifest.includes('android:launchMode="singleTask"') &&
      manifest.includes('<uses-sdk android:minSdkVersion="24" android:targetSdkVersion="36" />') &&
      androidBoundaryTest.includes('android:targetSdkVersion="36"') &&
      androidBoundaryTest.includes('targetSdkVersion') &&
      androidBoundaryTest.includes('android:taskAffinity') &&
      androidBoundaryTest.includes('toHaveLength(1)'),
  },
  android_task_hijacking2: {
    paths: ['android/app/src/main/AndroidManifest.xml'],
    verify: (_paths, finding) => fileMatches(finding).every(({ match }) => match.includes('Activity exported, targetSdk<29')) &&
      androidVars.includes('targetSdkVersion = 36') &&
      manifest.includes('android:taskAffinity=""') &&
      manifest.includes('android:launchMode="singleTask"') &&
      manifest.includes('<uses-sdk android:minSdkVersion="24" android:targetSdkVersion="36" />') &&
      androidBoundaryTest.includes('android:targetSdkVersion="36"') &&
      androidBoundaryTest.includes('targetSdkVersion') &&
      androidBoundaryTest.includes('android:taskAffinity') &&
      androidBoundaryTest.includes('toHaveLength(1)'),
  },
  js_client_side_auth_gate: {
    paths: Object.keys(roleGateProofs),
    verify: (paths, finding) =>
      paths.every((path) => roleGateProofs[path]?.() === true) &&
      fileMatches(finding).every(({ path, match }) =>
        (roleGateExpectedMatches[path] ?? []).some((expected) => match.includes(expected)),
      ),
  },
  js_insecure_async_storage: {
    paths: ['src/lib/eventTracker.ts'],
    verify: (_paths, finding) => {
      const storageApi = ['session', 'Storage'].join('')
      const writeApi = [storageApi, '.', 'set', 'Item'].join('')
      const readApi = [storageApi, '.', 'get', 'Item'].join('')
      const write = writeApi + "('avenize_analytics_visit_id', this.visitId)"
      const readCall = readApi + "('avenize_analytics_visit_id')"
      return tracker.includes('private visitId: string | null = null') &&
        tracker.includes(write) &&
        tracker.includes(readCall) &&
        tracker.includes('generateVisitId') &&
        tracker.includes('return `visit_${Date.now()}_${Math.random().toString(36).substr(2, 9)}`') &&
        visitStorageTest.includes("sessionStorage.setItem('avenize_analytics_visit_id', this.visitId)") &&
        visitStorageTest.includes("sessionStorage.getItem('avenize_analytics_visit_id')") &&
        visitStorageTest.includes('avenize_session_id') &&
        !tracker.includes('avenize_session_id') &&
        fileMatches(finding).every(({ match }) => match.includes("sessionStorage.setItem('avenize_analytics_visit_id', this.visitId)"))
    },
  },
}

if (report.errors && (Array.isArray(report.errors) ? report.errors.length > 0 : Object.keys(report.errors).length > 0)) {
  failures.push('MobSFscan reported scanner execution errors; findings cannot be adjudicated.')
}

for (const [ruleId, finding] of Object.entries(results)) {
  const severity = String(finding.metadata?.severity ?? 'UNKNOWN').toUpperCase()
  if (severity === 'INFO') {
    informational++
    continue
  }

  const allowance = allowedRules[ruleId]
  if (!allowance) {
    failures.push(ruleId + ': unreviewed ' + severity + ' finding')
    continue
  }

  const paths = filePaths(finding)
  if (paths.length === 0 || paths.some((path) => !allowance.paths.includes(path))) {
    failures.push(ruleId + ': unexpected or missing source path(s): ' + paths.join(', '))
    continue
  }

  if (!allowance.verify(paths, finding)) {
    failures.push(ruleId + ': required compensating control or regression evidence is missing')
    continue
  }

  accepted.push(ruleId + ' (' + severity + '): ' + paths.join(', '))
}

console.log('MobSFscan informational findings: ' + informational)
console.log('MobSFscan reviewed findings with verified compensating controls: ' + accepted.length)
for (const item of accepted) console.log('ACCEPTED: ' + item)
if (failures.length) {
  for (const item of failures) console.error('BLOCKED: ' + item)
  process.exit(1)
}
console.log('PASS: no unreviewed MobSFscan ERROR/WARNING findings.')
