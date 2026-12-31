#!/usr/bin/env node
import { readFile, readdir, stat, writeFile } from 'node:fs/promises'
import path from 'node:path'
import { spawnSync } from 'node:child_process'
import { createClient } from '@supabase/supabase-js'

const checks = []
const release = process.env.GATE_RELEASE ?? ''
const evidencePath = path.resolve(process.cwd(), 'ads-gate-evidence.json')
const evidenceRoot = path.resolve(process.cwd(), 'evidence') + path.sep
const DAY_MS = 24 * 60 * 60 * 1000

function add(criterion, id, label, status, detail = '') {
  checks.push({ criterion, id, label, status, ...(detail ? { detail } : {}) })
}
function pass(c, id, label, detail) { add(c, id, label, 'PASS', detail) }
function fail(c, id, label, detail) { add(c, id, label, 'FAIL', detail) }
function notTested(c, id, label, detail) { add(c, id, label, 'NOT TESTED', detail) }

async function readText(file) {
  try { return await readFile(file, 'utf8') } catch { return null }
}

let evidence = {}
try {
  evidence = JSON.parse(await readFile(evidencePath, 'utf8'))
  if (!evidence || typeof evidence !== 'object' || Array.isArray(evidence)) evidence = {}
} catch {
  evidence = {}
}

async function manual(criterion, id, label) {
  const item = evidence[id]
  if (!item || typeof item !== 'object') {
    notTested(criterion, id, label, 'No evidence entry in ads-gate-evidence.json')
    return
  }

  const result = String(item.result ?? '').toLowerCase()
  const by = typeof item.by === 'string' ? item.by.trim() : ''
  const timestamp = typeof item.date === 'string' ? Date.parse(item.date) : NaN
  const age = Date.now() - timestamp
  const file = typeof item.file === 'string' ? item.file.trim() : ''
  const filePath = file ? path.resolve(process.cwd(), file) : ''
  const relative = filePath ? path.relative(path.resolve(process.cwd(), 'evidence'), filePath) : ''
  const fileIsSafe = Boolean(filePath && relative && !relative.startsWith('..') && !path.isAbsolute(relative))
  let fileIsPresent = false

  if (fileIsSafe) {
    try {
      const info = await stat(filePath)
      fileIsPresent = info.isFile() && info.size > 0 && filePath.startsWith(evidenceRoot)
    } catch { fileIsPresent = false }
  }

  if (!['pass', 'fail'].includes(result) || !by || !Number.isFinite(timestamp) ||
      age < 0 || age >= DAY_MS || !release || item.release !== release || !fileIsPresent) {
    notTested(criterion, id, label, 'Evidence is missing, invalid, older than 24 hours, for another release, or has no non-empty evidence file')
    return
  }

  if (result === 'fail') fail(criterion, id, label, 'Fresh manual evidence records a failure')
  else pass(criterion, id, label, 'Fresh manual evidence matches the current release')
}

function runCheck(criterion, id, label, command, args) {
  const result = spawnSync(command, args, { encoding: 'utf8', stdio: 'pipe', shell: false })
  if (result.error) {
    notTested(criterion, id, label, `Could not execute check: ${result.error.code || result.error.name || 'execution error'}`)
  } else if (result.status === 0) {
    pass(criterion, id, label)
  } else if (result.status === null) {
    notTested(criterion, id, label, 'Check did not return an exit status')
  } else {
    const output = `${result.stderr || ''}\n${result.stdout || ''}`.trim().split('\n').filter(Boolean).at(-1)
    fail(criterion, id, label, `Exit ${result.status}${output ? `: ${output.slice(0, 240)}` : ''}`)
  }
}

function safeErrorCode(error) {
  return String(error?.code || error?.status || error?.name || 'ERROR').slice(0, 80)
}

function isPublishableKey(key) {
  if (key.startsWith('sb_publishable_')) return true
  const parts = key.split('.')
  if (parts.length !== 3) return false
  try {
    const payload = JSON.parse(Buffer.from(parts[1], 'base64url').toString('utf8'))
    return payload.role === 'anon'
  } catch { return false }
}

async function verifyProductionRelease() {
  const token = process.env.VERCEL_TOKEN ?? ''
  if (!release || !/^[0-9a-f]{40}$/i.test(release)) {
    notTested(2, 'vercel-release-identity', 'GATE_RELEASE matches the current Vercel production deployment', 'A valid GATE_RELEASE is required first')
    return
  }
  if (!token) {
    notTested(2, 'vercel-release-identity', 'GATE_RELEASE matches the current Vercel production deployment', 'VERCEL_TOKEN is missing from the protected Production environment')
    return
  }

  try {
    const projectId = 'prj_lhKViL5SoP123mxzLzGXY4AiucnT'
    const teamId = 'team_3aQajPMibBD6X0nVUmDB8JHp'
    const query = new URLSearchParams({ projectId, teamId, target: 'production', limit: '1' })
    const response = await fetch(`https://api.vercel.com/v6/deployments?${query.toString()}`, {
      headers: { authorization: `Bearer ${token}` },
      signal: AbortSignal.timeout(15000),
    })
    if (!response.ok) {
      notTested(2, 'vercel-release-identity', 'GATE_RELEASE matches the current Vercel production deployment', `Vercel API HTTP ${response.status}`)
      return
    }
    const payload = await response.json()
    const latest = Array.isArray(payload.deployments) ? payload.deployments[0] : null
    if (!latest || latest.state !== 'READY' || latest.target !== 'production') {
      notTested(2, 'vercel-release-identity', 'GATE_RELEASE matches the current Vercel production deployment', 'No READY production deployment was returned')
      return
    }
    const deployedSha = latest.meta?.githubCommitSha ?? latest.gitSource?.sha ?? ''
    if (!deployedSha) {
      notTested(2, 'vercel-release-identity', 'GATE_RELEASE matches the current Vercel production deployment', 'Vercel deployment has no Git commit SHA')
    } else if (deployedSha.toLowerCase() !== release.toLowerCase()) {
      fail(2, 'vercel-release-identity', 'GATE_RELEASE matches the current Vercel production deployment', 'Supplied release SHA does not match the latest READY production deployment')
    } else {
      pass(2, 'vercel-release-identity', 'GATE_RELEASE matches the current Vercel production deployment')
    }
  } catch (error) {
    notTested(2, 'vercel-release-identity', 'GATE_RELEASE matches the current Vercel production deployment', safeErrorCode(error))
  }
}

async function productionSecurityChecks() {
  const urlText = process.env.GATE_SUPABASE_URL ?? ''
  const anonKey = process.env.GATE_SUPABASE_ANON_KEY ?? ''
  const emailA = process.env.GATE_A_EMAIL ?? ''
  const passwordA = process.env.GATE_A_PASSWORD ?? ''
  const emailB = process.env.GATE_B_EMAIL ?? ''
  const passwordB = process.env.GATE_B_PASSWORD ?? ''
  const testAccounts = process.env.GATE_TEST_ACCOUNTS === 'yes'

  let url
  try { url = new URL(urlText) } catch { url = null }
  const productionUrl = Boolean(url && url.protocol === 'https:' && url.hostname === 'kgsgqvatyleetyquffya.supabase.co')
  if (urlText && !productionUrl) fail(2, 'production-url', 'Supabase URL is the production project', 'URL does not match the configured production project')
  else if (productionUrl) pass(2, 'production-url', 'Supabase URL is the production project')
  else notTested(2, 'production-url', 'Supabase URL is the production project', 'GATE_SUPABASE_URL is missing or invalid')

  const keyOk = Boolean(anonKey && isPublishableKey(anonKey))
  if (anonKey && !keyOk) fail(2, 'publishable-key-only', 'Gate uses a publishable/anon key only', 'Key is not recognisable as a Supabase publishable or anon key')
  else if (keyOk) pass(2, 'publishable-key-only', 'Gate uses a publishable/anon key only')
  else notTested(2, 'publishable-key-only', 'Gate uses a publishable/anon key only', 'GATE_SUPABASE_ANON_KEY is missing')

  const accountInputs = Boolean(emailA && passwordA && emailB && passwordB && emailA.toLowerCase() !== emailB.toLowerCase())
  if (!testAccounts) notTested(2, 'dedicated-test-accounts', 'Only dedicated test accounts are used', 'GATE_TEST_ACCOUNTS must equal yes')
  else if (!accountInputs) notTested(2, 'dedicated-test-accounts', 'Only dedicated test accounts are used', 'Both distinct A/B test-account credentials are required')
  else pass(2, 'dedicated-test-accounts', 'Only dedicated test accounts are used')

  if (!release || !/^[0-9a-f]{40}$/i.test(release)) {
    notTested(2, 'release-identity', 'GATE_RELEASE is a full commit SHA', 'GATE_RELEASE must be the 40-character production release SHA')
  } else {
    pass(2, 'release-identity', 'GATE_RELEASE is a full commit SHA')
  }
  await verifyProductionRelease()

  if (!productionUrl || !keyOk || !testAccounts || !accountInputs) {
    for (const id of ['auth-A', 'auth-B', 'staff-A', 'staff-B', 'business-separation', 'B-seed-contacts', 'B-seed-deals', 'B-seed-invoices', 'isolation-contacts-auto', 'isolation-deals-auto', 'isolation-invoices-auto', 'isolation-products-auto', 'isolation-transactions-auto', 'isolation-staff-auto', 'rate-limit-rpc']) {
      notTested(2, id, id.replaceAll('-', ' '), 'Production test-account preconditions are incomplete')
    }
    return
  }

  const options = { auth: { autoRefreshToken: false, persistSession: false, detectSessionInUrl: false } }
  const a = createClient(urlText, anonKey, options)
  const b = createClient(urlText, anonKey, options)
  let staffA = null
  let staffB = null

  try {
    const loginA = await a.auth.signInWithPassword({ email: emailA, password: passwordA })
    if (loginA.error) fail(2, 'auth-A', 'Dedicated business A account can authenticate', safeErrorCode(loginA.error))
    else pass(2, 'auth-A', 'Dedicated business A account can authenticate')

    const loginB = await b.auth.signInWithPassword({ email: emailB, password: passwordB })
    if (loginB.error) fail(2, 'auth-B', 'Dedicated business B account can authenticate', safeErrorCode(loginB.error))
    else pass(2, 'auth-B', 'Dedicated business B account can authenticate')

    if (!loginA.error) {
      const currentA = await a.rpc('get_current_staff')
      const rows = Array.isArray(currentA.data) ? currentA.data : []
      if (currentA.error) fail(2, 'staff-A', 'Business A resolves its own staff membership', safeErrorCode(currentA.error))
      else if (rows.length !== 1 || !rows[0]?.business_id || !rows[0]?.id) fail(2, 'staff-A', 'Business A resolves its own staff membership', `Expected exactly one active staff row; received ${rows.length}`)
      else { staffA = rows[0]; pass(2, 'staff-A', 'Business A resolves its own staff membership') }
    } else notTested(2, 'staff-A', 'Business A resolves its own staff membership', 'Business A authentication failed')

    if (!loginB.error) {
      const currentB = await b.rpc('get_current_staff')
      const rows = Array.isArray(currentB.data) ? currentB.data : []
      if (currentB.error) fail(2, 'staff-B', 'Business B resolves its own staff membership', safeErrorCode(currentB.error))
      else if (rows.length !== 1 || !rows[0]?.business_id || !rows[0]?.id) fail(2, 'staff-B', 'Business B resolves its own staff membership', `Expected exactly one active staff row; received ${rows.length}`)
      else { staffB = rows[0]; pass(2, 'staff-B', 'Business B resolves its own staff membership') }
    } else notTested(2, 'staff-B', 'Business B resolves its own staff membership', 'Business B authentication failed')

    if (staffA && staffB) {
      if (staffA.business_id === staffB.business_id) fail(2, 'business-separation', 'A and B are different businesses', 'The dedicated accounts resolve to the same business')
      else pass(2, 'business-separation', 'A and B are different businesses')

      const ownStaffA = await a.from('staff').select('id').eq('id', staffA.id).eq('user_id', loginA.data.user.id).maybeSingle()
      if (ownStaffA.error || !ownStaffA.data) fail(2, 'own-staff-A-auto', 'Business A staff can read its own staff record', safeErrorCode(ownStaffA.error))
      else pass(2, 'own-staff-A-auto', 'Business A staff can read its own staff record')

      const ownStaffB = await b.from('staff').select('id').eq('id', staffB.id).eq('user_id', loginB.data.user.id).maybeSingle()
      if (ownStaffB.error || !ownStaffB.data) fail(2, 'own-staff-B-auto', 'Business B staff can read its own staff record', safeErrorCode(ownStaffB.error))
      else pass(2, 'own-staff-B-auto', 'Business B staff can read its own staff record')

      for (const table of ['contacts', 'deals', 'invoices']) {
        const seeded = await b.from(table).select('id', { count: 'exact', head: true }).eq('business_id', staffB.business_id)
        if (seeded.error) fail(2, `B-seed-${table}`, `Business B has a test ${table} record`, safeErrorCode(seeded.error))
        else if ((seeded.count ?? 0) < 1) fail(2, `B-seed-${table}`, `Business B has a test ${table} record`, 'Business B must have at least one contact, deal, and invoice')
        else pass(2, `B-seed-${table}`, `Business B has a test ${table} record`, `Count ${seeded.count}`)
      }

      for (const table of ['contacts', 'deals', 'invoices', 'leads', 'products', 'transactions', 'staff']) {
        const probe = await a.from(table).select('id').eq('business_id', staffB.business_id).limit(10)
        if (probe.error) fail(2, `isolation-${table}-auto`, `Business A cannot read business B ${table}`, safeErrorCode(probe.error))
        else if ((probe.data ?? []).length > 0) fail(2, `isolation-${table}-auto`, `Business A cannot read business B ${table}`, `Leaked ${probe.data.length} row(s)`)
        else pass(2, `isolation-${table}-auto`, `Business A cannot read business B ${table}`)
      }
    } else {
      notTested(2, 'business-separation', 'A and B are different businesses', 'Both staff memberships must resolve')
      notTested(2, 'own-staff-A-auto', 'Business A staff can read its own staff record', 'Business A staff membership is unavailable')
      notTested(2, 'own-staff-B-auto', 'Business B staff can read its own staff record', 'Business B staff membership is unavailable')
      for (const table of ['contacts', 'deals', 'invoices']) notTested(2, `B-seed-${table}`, `Business B has a test ${table} record`, 'Business B staff membership is unavailable')
      for (const table of ['contacts', 'deals', 'invoices', 'leads', 'products', 'transactions', 'staff']) notTested(2, `isolation-${table}-auto`, `Business A cannot read business B ${table}`, 'Both staff memberships must resolve')
    }

    if (!loginA.error) {
      const rate = await a.rpc('check_auth_rate_limit', {
        p_identifier: `ads-gate:${emailA.toLowerCase()}`,
        p_action: 'login',
        p_max_attempts: 5,
        p_window_seconds: 300,
        p_lockout_seconds: 900,
      })
      if (rate.error?.code === '42501') pass(2, 'rate-limit-rpc', 'Client cannot bypass the private auth rate-limit check; failure is denied')
      else if (Array.isArray(rate.data) && rate.data[0]?.allowed === false) pass(2, 'rate-limit-rpc', 'Auth rate-limit check denies a blocked identity')
      else if (Array.isArray(rate.data) && rate.data[0]?.allowed === true) fail(2, 'rate-limit-rpc', 'Auth rate-limit check fails closed', 'The client-visible check returned allowed=true')
      else notTested(2, 'rate-limit-rpc', 'Auth rate-limit check fails closed', safeErrorCode(rate.error))
    } else notTested(2, 'rate-limit-rpc', 'Auth rate-limit check fails closed', 'Business A authentication failed')
  } catch (error) {
    notTested(2, 'production-security-execution', 'Production security checks complete', safeErrorCode(error))
  } finally {
    await Promise.allSettled([a.auth.signOut(), b.auth.signOut()])
  }
}

async function edgeFunctionChecks() {
  let sourceFiles = []
  async function walkSource(dir) {
    let entries
    try { entries = await readdir(dir, { withFileTypes: true }) } catch { return }
    for (const entry of entries) {
      const full = path.join(dir, entry.name)
      if (entry.isDirectory()) await walkSource(full)
      else if (/\.(ts|tsx|js|jsx)$/.test(entry.name)) sourceFiles.push(full)
    }
  }
  await walkSource('src')

  const exposed = new Set()
  let dynamicInvokes = 0
  for (const file of sourceFiles) {
    const source = await readText(file)
    if (!source) continue
    const matches = [...source.matchAll(/functions\.invoke\(\s*(['"\x60])([^'"\x60]+)\1/g)]
    for (const match of matches) exposed.add(match[2])
    const invokeCount = (source.match(/functions\.invoke\s*\(/g) ?? []).length
    dynamicInvokes += Math.max(0, invokeCount - matches.length)
    for (const match of source.matchAll(/\/functions\/v1\/([a-z0-9-]+)/gi)) exposed.add(match[1])
  }

  if (dynamicInvokes > 0) {
    fail(3, 'exposed-function-inventory', 'Every frontend Edge Function has a statically auditable name', String(dynamicInvokes) + ' dynamic function invocation(s) could not be inventoried')
  } else {
    pass(3, 'exposed-function-inventory', 'Every frontend Edge Function has a statically auditable name', String(exposed.size) + ' exposed function(s) discovered')
  }

  if (exposed.size === 0) {
    fail(3, 'exposed-function-inventory', 'Frontend Edge Function inventory is non-empty', 'No exposed function calls were discovered')
    return
  }

  let entries = []
  try { entries = await readdir('supabase/functions', { withFileTypes: true }) } catch {
    fail(3, 'edge-function-source', 'Edge function source inventory exists', 'supabase/functions could not be read')
    return
  }
  const sourceFunctions = new Set()
  for (const entry of entries) {
    if (!entry.isDirectory() || entry.name.startsWith('_')) continue
    try {
      const files = await readdir(path.join('supabase/functions', entry.name))
      if (files.some(file => /^index\.(ts|js)$/.test(file))) sourceFunctions.add(entry.name)
    } catch { /* no entry point means it is not a deployable function */ }
  }

  const urlText = process.env.GATE_SUPABASE_URL ?? ''
  const anonKey = process.env.GATE_SUPABASE_ANON_KEY ?? ''
  let base
  try { base = new URL(urlText) } catch { base = null }

  for (const name of [...exposed].sort()) {
    if (!sourceFunctions.has(name)) {
      fail(3, 'fn-' + name, name + ' is present in source', 'Frontend calls a function with no Edge Function entry point')
      continue
    }
    if (!base || !anonKey || base.hostname !== 'kgsgqvatyleetyquffya.supabase.co') {
      notTested(3, 'fn-' + name, name + ' OPTIONS endpoint', 'Production Supabase URL/key are unavailable')
      continue
    }

    try {
      const endpoint = urlText.replace(/\/$/, '') + '/functions/v1/' + name
      const response = await fetch(endpoint, {
        method: 'OPTIONS',
        headers: {
          apikey: anonKey,
          authorization: 'Bearer ' + anonKey,
          origin: 'https://app.avenize.com',
          'access-control-request-method': 'POST',
          'access-control-request-headers': 'authorization,content-type,apikey',
        },
        signal: AbortSignal.timeout(15000),
      })
      const allowOrigin = response.headers.get('access-control-allow-origin')
      if (response.status < 200 || response.status >= 300) {
        fail(3, 'fn-' + name, name + ' OPTIONS endpoint', 'Unexpected OPTIONS HTTP ' + response.status)
      } else if (allowOrigin !== '*' && allowOrigin !== 'https://app.avenize.com') {
        fail(3, 'fn-' + name, name + ' OPTIONS endpoint', 'Expected CORS allow-origin header is missing')
      } else {
        pass(3, 'fn-' + name, name + ' OPTIONS endpoint', 'OPTIONS HTTP ' + response.status + '; CORS origin accepted (preflight only, not behaviour)')
      }
    } catch (error) {
      notTested(3, 'fn-' + name, name + ' OPTIONS endpoint', safeErrorCode(error))
    }
  }
}

// Criterion 1 — lead capture.
const contactSource = await readText('src/pages/Contact.tsx')
const leadCaptureSource = await readText('src/pages/LeadCapture.tsx')
const leadEdgeSource = await readText('supabase/functions/platform-lead-capture/index.ts')
const leadRateLimitMigration = await readText('supabase/migrations/20261231171500_platform_lead_capture.sql')
const platformLeadsPanelSource = await readText('src/components/riverways/PlatformLeadsPanel.tsx')
const supabaseConfig = await readText('supabase/config.toml')
const leadFailureVisible = Boolean(
  leadCaptureSource &&
  /if\s*\(submitError\s*\|\|\s*result\?\.ok\s*!==\s*true\)/.test(leadCaptureSource) &&
  /setError\s*\(/.test(leadCaptureSource)
)
const leadInsertFailureVisible = Boolean(
  leadEdgeSource &&
  /if\s*\(insertError\s*\|\|\s*!lead\)[\s\S]*?lead_save_failed/.test(leadEdgeSource) &&
  /p_source_detail: "lead_capture_failed"/.test(leadEdgeSource)
)
const anonCredentialHandled = Boolean(leadEdgeSource && /isAnonymousCredential/.test(leadEdgeSource))
const tenantMembershipVerified = Boolean(
  leadEdgeSource &&
  /admin\.auth\.getUser\(token\)/.test(leadEdgeSource) &&
  /eq\("user_id", user\.id\)[\s\S]*?eq\("business_id", requestedBusinessId\)[\s\S]*?eq\("active", true\)/.test(leadEdgeSource)
)
const platformLeadReadIsAdminScoped = Boolean(
  leadRateLimitMigration &&
  /CREATE POLICY leads_platform_admin_select/.test(leadRateLimitMigration) &&
  /public\.is_riverways_admin\(auth\.uid\(\)\)/.test(leadRateLimitMigration) &&
  platformLeadsPanelSource &&
  /from\('leads'\)/.test(platformLeadsPanelSource) &&
  /\.is\('business_id', null\)/.test(platformLeadsPanelSource)
)
const publicLeadFunctionConfigured = Boolean(
  supabaseConfig &&
  /\[functions\.platform-lead-capture\]\s*verify_jwt = false/.test(supabaseConfig)
)
if (
  contactSource && /LeadCapture/.test(contactSource) &&
  leadCaptureSource && /<form\s+onSubmit=\{handleSubmit\}/.test(leadCaptureSource) &&
  /functions\.invoke\(['"]platform-lead-capture['"]/.test(leadCaptureSource) &&
  leadEdgeSource && /consume_platform_event_rate_limit/.test(leadEdgeSource) &&
  leadFailureVisible && leadInsertFailureVisible && anonCredentialHandled &&
  tenantMembershipVerified && platformLeadReadIsAdminScoped && publicLeadFunctionConfigured
) {
  pass(1, 'contact-form-source', 'Contact form persists through protected lead intake; errors stay visible; Ops read is admin-scoped')
} else {
  fail(1, 'contact-form-source', 'Contact form persists through protected lead intake; errors stay visible; Ops read is admin-scoped', 'Contact form, protected endpoint, fail-closed limit, tenant membership, admin read policy, or public function config is missing')
}
await manual(1, 'lead-phone', 'A lead sent from a phone appears in Riverways Admin with its source')
await manual(1, 'lead-failure', 'A failed lead submission shows an error and retains the entered details')

// Criterion 2 — security, tenant isolation, and fail-closed rate limiting.
const authSecurity = await readText('src/lib/authSecurity.ts')
const leadRateLimitSource = await readText('supabase/functions/platform-lead-capture/index.ts')
const leadRateLimitMigration = await readText('supabase/migrations/20261231171500_platform_lead_capture.sql')
const clientLimiterRemoved = Boolean(authSecurity && !/(check_auth_rate_limit|record_auth_failure|reset_auth_rate_limit|FAIL_OPEN)/.test(authSecurity))
const leadCheckFailsClosed = Boolean(
  leadRateLimitSource &&
  /if\s*\(rateError\s*\|\|\s*!verdict[\s\S]*?rate_limit_unavailable[\s\S]*?503/.test(leadRateLimitSource)
)
const limiterIsServerOnly = Boolean(
  leadRateLimitMigration &&
  /REVOKE ALL ON FUNCTION public\.consume_platform_event_rate_limit\(TEXT\) FROM PUBLIC, anon, authenticated/.test(leadRateLimitMigration) &&
  /GRANT EXECUTE ON FUNCTION public\.consume_platform_event_rate_limit\(TEXT\) TO service_role/.test(leadRateLimitMigration)
)
if (clientLimiterRemoved && leadCheckFailsClosed && limiterIsServerOnly) {
  pass(2, 'rate-limit-source-code', 'Rate-limit errors deny lead requests; the limiter is private and fail-closed')
} else {
  fail(2, 'rate-limit-source-code', 'Rate-limit errors deny lead requests; the limiter is private and fail-closed', 'Client fail-open code, fail-closed endpoint handling, or service-role-only grants are missing')
}
await productionSecurityChecks()
await manual(2, 'rate-limit-source', 'A failed rate-limit check refuses the request')

// Criterion 3 — nothing dead.
await edgeFunctionChecks()
runCheck(3, 'dead-ui-scan', 'No exposed dead UI controls', 'python3', ['scripts/check_dead_ui.py'])
await manual(3, 'buttons', 'Every visible button works or is hidden')

// Criterion 4 — two fresh customer journeys.
await manual(4, 'journey-run-1', 'Fresh-account signup, invite, contact, deal, and invoice journey run one')
await manual(4, 'journey-run-2', 'Fresh-account signup, invite, contact, deal, and invoice journey run two')

// Criterion 5 — no silent errors, duplicate submits, or broken loading states.
runCheck(5, 'silent-catch-scan', 'No open silent catches', 'node', ['scripts/check_silent_catch.mjs'])
runCheck(5, 'unchecked-mutations-scan', 'No unchecked mutations', 'node', ['scripts/check_unchecked_mutations.mjs'])
await manual(5, 'journey-ux', 'No silent errors, double submits, or broken loading states across the two journeys')

// Criterion 6 — failures create visible, realtime Ops Console incidents.
const signupSource = await readText('src/pages/Signup.tsx')
const authFailureSource = await readText('supabase/functions/platform-auth-failure/index.ts')
const leadFailureSource = await readText('supabase/functions/platform-lead-capture/index.ts')
const alertMigration = await readText('supabase/migrations/20261231180000_ads_gate_failure_alerts.sql')
const opsDashboardSource = await readText('src/pages/PlatformOpsDashboard.tsx')
const alertPipelineReady = Boolean(
  signupSource && /platform-auth-failure/.test(signupSource) &&
  authFailureSource && /p_source_detail: "signup_failed"/.test(authFailureSource) &&
  leadFailureSource && /p_source_detail: "lead_capture_failed"/.test(leadFailureSource) &&
  supabaseConfig && /\[functions\.platform-auth-failure\]\s*verify_jwt = false/.test(supabaseConfig) &&
  leadFailureSource && /admin\.rpc\("log_platform_error"/.test(leadFailureSource) &&
  alertMigration && /payment_failed/.test(alertMigration) &&
  /signup\.failure_count_5m/.test(alertMigration) &&
  /lead\.failure_count_15m/.test(alertMigration) &&
  /payment\.failure_count_15m/.test(alertMigration) &&
  /GRANT EXECUTE ON FUNCTION public\.platform_ops\(\) TO authenticated/.test(alertMigration) &&
  /GRANT EXECUTE ON FUNCTION public\.evaluate_platform_alerts\(\) TO service_role/.test(alertMigration) &&
  /GRANT EXECUTE ON FUNCTION public\.log_platform_error/.test(alertMigration) &&
  /GRANT SELECT ON TABLE public\.platform_error_events, public\.platform_incidents/.test(alertMigration) &&
  /CREATE POLICY platform_error_events_admin_select/.test(alertMigration) &&
  /CREATE POLICY platform_incidents_admin_select/.test(alertMigration) &&
  /CREATE TRIGGER trg_payment_failure_platform_alert/.test(alertMigration) &&
  /ALTER PUBLICATION supabase_realtime ADD TABLE public\.platform_incidents/.test(alertMigration) &&
  /cron\.schedule/.test(alertMigration) &&
  opsDashboardSource && /postgres_changes/.test(opsDashboardSource) && /platform_incidents/.test(opsDashboardSource)
)
if (alertPipelineReady) {
  pass(6, 'alert-pipeline-source', 'Signup, lead, and payment failures feed the realtime Ops Console')
} else {
  fail(6, 'alert-pipeline-source', 'Signup, lead, and payment failures feed the realtime Ops Console', 'A failure reporter, threshold, evaluator permission, cron, publication, or realtime Ops subscriber is missing')
}
await manual(6, 'alert-signup', 'A server-side signup failure (429 or 5xx) creates a visible alert in the Ops Console')
await manual(6, 'alert-lead', 'A lead persistence failure creates a visible alert in the Ops Console')
await manual(6, 'alert-payment', 'A failed payment transaction creates a visible alert in the Ops Console')

const criteria = Array.from({ length: 6 }, (_, index) => {
  const criterion = index + 1
  const items = checks.filter(check => check.criterion === criterion)
  const status = items.some(item => item.status === 'FAIL')
    ? 'FAIL'
    : items.length > 0 && items.every(item => item.status === 'PASS')
      ? 'PASS'
      : 'NOT TESTED'
  return { criterion, status, passed: items.filter(item => item.status === 'PASS').length, failed: items.filter(item => item.status === 'FAIL').length, notTested: items.filter(item => item.status === 'NOT TESTED').length }
})

const open = criteria.every(item => item.status === 'PASS')
const report = {
  gate: 'AVENIZE_ADS_GATE',
  decision: open ? 'OPEN' : 'CLOSED',
  release: release || null,
  criteria,
  checks,
  summary: {
    passed: checks.filter(item => item.status === 'PASS').length,
    failed: checks.filter(item => item.status === 'FAIL').length,
    notTested: checks.filter(item => item.status === 'NOT TESTED').length,
  },
}
const output = JSON.stringify(report, null, 2)
console.log(output)
try { await writeFile('ads-gate-report.json', output + '\n', 'utf8') } catch { /* stdout remains the authoritative report */ }
process.exitCode = open ? 0 : 1
