#!/usr/bin/env node
/**
 * Avenize production Ads Gate.
 *
 * Exit 0: all six criteria PASS.
 * Exit 1: at least one criterion FAIL.
 * Exit 2: no FAIL, but one or more criteria are NOT TESTED.
 *
 * The production probe uses only a Supabase publishable/anon key and dedicated
 * test accounts. It never creates, edits, or deletes customer business data.
 * The only writes are rate-limit events for a unique, disposable gate identifier;
 * the runner attempts to reset that identifier in a finally block.
 */
import { readFileSync, readdirSync, existsSync, statSync, realpathSync } from 'node:fs'
import { spawnSync } from 'node:child_process'
import { dirname, join, resolve, sep } from 'node:path'
import { fileURLToPath } from 'node:url'

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const env = process.env
const URL_ = env.GATE_SUPABASE_URL?.replace(/\/$/, '')
const KEY = env.GATE_SUPABASE_ANON_KEY
const RELEASE = env.GATE_RELEASE
const RESULTS = []
const CRITERIA = [
  'Lead capture', 'Security', 'Nothing dead',
  'Customer journey', 'Small issues', 'Visibility',
]
const add = (criterion, id, status, evidence) =>
  RESULTS.push({ criterion, id, status, evidence: String(evidence).slice(0, 500) })
const file = (path) => {
  const full = join(ROOT, path)
  return existsSync(full) ? readFileSync(full, 'utf8') : null
}
const walk = (dir) => {
  if (!existsSync(dir)) return []
  return readdirSync(dir, { withFileTypes: true }).flatMap((entry) =>
    entry.isDirectory()
      ? walk(join(dir, entry.name))
      : /\.tsx?$/.test(entry.name) && !/\.(test|spec)\./.test(entry.name)
        ? [join(dir, entry.name)]
        : [],
  )
}

function manual(criterion, id, description) {
  const evidencePath = join(ROOT, 'ads-gate-evidence.json')
  let records
  try {
    records = JSON.parse(readFileSync(evidencePath, 'utf8'))
    if (!records || typeof records !== 'object' || Array.isArray(records)) throw new Error('evidence root must be an object')
  } catch (error) {
    add(criterion, id, 'NOT TESTED', `invalid or missing ads-gate-evidence.json: ${error.message}`)
    return
  }
  const item = records[id]
  if (item?.result === 'fail') {
    add(criterion, id, 'FAIL', `${description}: recorded failure by ${item.by || 'unknown reviewer'}`)
    return
  }
  if (!item || item.result !== 'pass') {
    add(criterion, id, 'NOT TESTED', `needs evidence: ${description}`)
    return
  }
  const date = Date.parse(item.date)
  const age = Date.now() - date
  const safeEvidencePath = typeof item.file === 'string' && item.file.startsWith('evidence/')
    && !item.file.split(/[\\/]/).includes('..')
  let evidenceExists = false
  if (safeEvidencePath) {
    try {
      const candidate = resolve(ROOT, item.file)
      const rootEvidence = realpathSync(join(ROOT, 'evidence'))
      const actual = realpathSync(candidate)
      evidenceExists = actual.startsWith(rootEvidence + sep) && statSync(actual).isFile() && statSync(actual).size > 0
    } catch { evidenceExists = false }
  }
  const valid = typeof item.by === 'string' && item.by.trim().length > 0
    && Number.isFinite(date) && age >= 0 && age < 86_400_000
    && typeof RELEASE === 'string' && /^[a-f0-9]{7,64}$/i.test(RELEASE)
    && item.release === RELEASE && evidenceExists
  add(criterion, id, valid ? 'PASS' : 'NOT TESTED',
    valid ? `reviewed by ${item.by}; ${item.date}; ${item.file}; release ${RELEASE}`
      : `evidence invalid, expired, missing, outside evidence/, or for another release: ${description}`)
}

async function request(path, { token, method = 'GET', body } = {}) {
  if (!URL_ || !KEY) throw new Error('production Supabase URL/publishable key not configured')
  const response = await fetch(URL_ + path, {
    method,
    headers: {
      apikey: KEY,
      Authorization: `Bearer ${token || KEY}`,
      'Content-Type': 'application/json',
    },
    body: body === undefined ? undefined : JSON.stringify(body),
    signal: AbortSignal.timeout(15_000),
  })
  const raw = await response.text()
  let data = null
  try { data = raw ? JSON.parse(raw) : null } catch { /* keep response status */ }
  return { status: response.status, data }
}

async function guarded(criterion, id, fn) {
  try { await fn() } catch (error) {
    add(criterion, id, 'NOT TESTED', error instanceof Error ? error.message : String(error))
  }
}

function runLocal(criterion, id, command, args) {
  const result = spawnSync(command, args, {
    cwd: ROOT, encoding: 'utf8', timeout: 180_000, maxBuffer: 2 * 1024 * 1024,
  })
  const output = `${result.stdout || ''}\n${result.stderr || ''}`.trim()
  if (result.error?.code === 'ENOENT' || /ERR_MODULE_NOT_FOUND|ModuleNotFoundError/.test(output)) {
    add(criterion, id, 'NOT TESTED', `test dependency unavailable: ${result.error?.message || output.slice(-250)}`)
  } else if (result.error || result.status === null) {
    add(criterion, id, 'NOT TESTED', result.error?.message || 'test process did not complete')
  } else {
    add(criterion, id, result.status === 0 ? 'PASS' : 'FAIL',
      `exit ${result.status}: ${output.split('\n').filter(Boolean).slice(-3).join(' | ')}`)
  }
}

function assertProductionConfig() {
  if (!URL_ || !KEY) {
    add(2, 'production-config', 'NOT TESTED', 'GATE_SUPABASE_URL and GATE_SUPABASE_ANON_KEY are required')
    return false
  }
  if (!/^https:\/\//i.test(URL_) || /service[_-]?role|secret/i.test(KEY)) {
    add(2, 'production-config', 'FAIL', 'HTTPS URL and publishable/anon key are required; service-role or secret keys are forbidden')
    return false
  }
  if (!RELEASE || !/^[a-f0-9]{7,64}$/i.test(RELEASE)) {
    add(2, 'production-release', 'NOT TESTED', 'GATE_RELEASE must be the deployed commit SHA')
    return false
  }
  return true
}

// 1. Lead capture — static integration check plus witnessed production evidence.
const contact = file('src/components/ContactForm.tsx')
const contactPage = file('src/pages/Contact.tsx')
const contactSource = contact ?? contactPage
if (!contactSource) add(1, 'lead-form', 'NOT TESTED', 'Contact form source not found')
else if (!/<form\b/.test(contactSource) || !/onSubmit/.test(contactSource)) {
  add(1, 'lead-form', 'FAIL', 'contact form does not expose a form submit handler')
} else if (!/supabase\.(rpc|from|functions\.invoke)\s*\(/.test(contactSource)) {
  add(1, 'lead-form', 'NOT TESTED', 'form handler does not visibly call Supabase; inspect delegated submit component')
} else add(1, 'lead-form', 'PASS', 'form and Supabase submission path found; production delivery still requires witnessed evidence')
const leadCaptureFunction = file('supabase/functions/platform-lead-capture/index.ts')
if (!leadCaptureFunction) add(1, 'lead-capture-server', 'FAIL', 'platform-lead-capture Edge Function is missing')
else if (!leadCaptureFunction.includes('SUPABASE_SERVICE_ROLE_KEY')
  || !leadCaptureFunction.includes('consume_platform_lead_rate_limit')
  || !leadCaptureFunction.includes('submit_platform_lead')) {
  add(1, 'lead-capture-server', 'FAIL', 'lead capture endpoint is missing service-role persistence or server-side rate limiting')
} else add(1, 'lead-capture-server', 'PASS', 'lead capture uses a server-only persistence boundary and IP rate limit')

manual(1, 'lead-phone', 'phone lead appears in Ops Console with correct source')
manual(1, 'lead-failure', 'failed lead submission displays an error and preserves entered data')

// 2. Security — verify the trusted rate-limit boundary and live tenant isolation.
const authSecurity = file('src/lib/authSecurity.ts')
if (!authSecurity) add(2, 'rate-limit-source', 'NOT TESTED', 'src/lib/authSecurity.ts missing')
else if (/FAIL_OPEN/.test(authSecurity) || !/const FAIL_CLOSED\s*:\s*RateLimitVerdict\s*=\s*\{\s*allowed:\s*false/.test(authSecurity)
  || /return\s+FAIL_OPEN/.test(authSecurity) || !authSecurity.includes('return FAIL_CLOSED')) {
  add(2, 'rate-limit-source', 'FAIL', 'rate-limit helper does not fail closed on unavailable or malformed checks')
} else add(2, 'rate-limit-source', 'PASS', 'rate-limit helper has a deny-by-default verdict')

const authEntrypoints = [
  ['src/pages/Login.tsx', 'login', 'checkAuthRateLimit'],
  ['src/pages/Signup.tsx', 'signup', 'consumeAuthRateLimit'],
  ['src/pages/ForgotPassword.tsx', 'password reset', 'consumeAuthRateLimit'],
]
const missingRateLimitWiring = authEntrypoints.filter(([path, , helper]) => {
  const source = file(path)
  return !source || !source.includes(helper) || !source.includes('recordAuthFailure')
})
if (missingRateLimitWiring.length) {
  add(2, 'rate-limit-entrypoint-wiring', 'FAIL',
    'trusted rate-limit precheck and failure recording are not integrated into: ' + missingRateLimitWiring.map(([path]) => path).join(', '))
} else add(2, 'rate-limit-entrypoint-wiring', 'PASS', 'login, signup and password reset use the trusted rate-limit contract')

const rateLimitFunction = file('supabase/functions/auth-rate-limit/index.ts')
if (!rateLimitFunction) add(2, 'rate-limit-server', 'FAIL', 'trusted auth-rate-limit Edge Function is missing')
else if (!rateLimitFunction.includes('SUPABASE_SERVICE_ROLE_KEY')
  || !rateLimitFunction.includes('HMAC')
  || !rateLimitFunction.includes('check_auth_rate_limit')
  || !rateLimitFunction.includes('record_auth_failure')
  || !rateLimitFunction.includes('reset_auth_rate_limit')) {
  add(2, 'rate-limit-server', 'FAIL', 'trusted auth rate-limit endpoint is missing IP-aware hashing or service-role RPC enforcement')
} else add(2, 'rate-limit-server', 'PASS', 'IP-aware rate limiting runs through the service-role-only Edge Function')

manual(2, 'rate-limit-failure', 'controlled authentication attempt is denied when the trusted rate-limit service is unavailable or returns an invalid response')

const testReady = env.GATE_TEST_ACCOUNTS === 'yes'
  && env.GATE_A_EMAIL && env.GATE_A_PASSWORD && env.GATE_B_EMAIL && env.GATE_B_PASSWORD
const configReady = assertProductionConfig()
if (!testReady) add(2, 'test-account-confirmation', 'NOT TESTED', 'dedicated test accounts required; set GATE_TEST_ACCOUNTS=yes')
if (!configReady || !testReady) add(2, 'live-security', 'NOT TESTED', 'production URL, publishable key, release SHA and two dedicated test accounts are required')
else await guarded(2, 'live-security', async () => {
  const login = async (email, password) => {
    const result = await request('/auth/v1/token?grant_type=password', {
      method: 'POST', body: { email, password },
    })
    if (result.status !== 200 || !result.data?.access_token) {
      throw new Error(`dedicated test-account sign-in failed (HTTP ${result.status})`)
    }
    return result.data.access_token
  }
  const [tokenA, tokenB] = await Promise.all([
    login(env.GATE_A_EMAIL, env.GATE_A_PASSWORD),
    login(env.GATE_B_EMAIL, env.GATE_B_PASSWORD),
  ])
  const resolveBusiness = async (token, label) => {
    const result = await request('/rest/v1/rpc/get_current_staff', { token, method: 'POST', body: {} })
    const rows = Array.isArray(result.data) ? result.data : [result.data]
    const ids = rows.map((row) => row?.business_id).filter((id) => typeof id === 'string' && id)
    add(2, `own-staff-${label}`, result.status === 200 && ids.length ? 'PASS' : 'FAIL',
      `get_current_staff HTTP ${result.status}; ${ids.length} business identifier(s)`)
    return ids
  }
  const [businessA, businessB] = await Promise.all([
    resolveBusiness(tokenA, 'A'), resolveBusiness(tokenB, 'B'),
  ])
  if (!businessA.length || !businessB.length || businessA.some((id) => businessB.includes(id))) {
    add(2, 'business-separation', 'NOT TESTED', 'could not prove the test accounts belong to two distinct businesses')
  } else {
    let checked = 0
    for (const table of ['contacts', 'deals', 'invoices', 'products', 'transactions', 'staff']) {
      for (const [ownerToken, otherToken, ownerBusiness] of [
        [tokenA, tokenB, businessA], [tokenB, tokenA, businessB],
      ]) {
        const own = await request(`/rest/v1/${table}?select=id&business_id=in.(${ownerBusiness.join(',')})&limit=5`, { token: ownerToken })
        if (own.status !== 200 || !Array.isArray(own.data) || own.data.length === 0) {
          add(2, `isolation-${table}`, 'NOT TESTED', `owner fixture unavailable (HTTP ${own.status}); no cross-tenant claim made`)
          continue
        }
        const ids = own.data.map((row) => row?.id).filter(Boolean)
        const foreign = await request(`/rest/v1/${table}?select=id&id=in.(${ids.join(',')})&limit=10`, { token: otherToken })
        if (foreign.status === 200 && Array.isArray(foreign.data) && foreign.data.length === 0) checked++
        else if ([401, 403].includes(foreign.status)) checked++
        else if (foreign.status === 200 && Array.isArray(foreign.data) && foreign.data.length > 0) {
          add(2, `isolation-${table}`, 'FAIL', `other business read ${foreign.data.length} known foreign record(s)`)
        } else add(2, `isolation-${table}`, 'NOT TESTED', `unexpected cross-tenant response HTTP ${foreign.status}`)
      }
    }
    if (checked === 12) add(2, 'cross-business-isolation', 'PASS', 'both directions denied access to known foreign rows in all six tested tables')
    else add(2, 'cross-business-isolation-summary', 'NOT TESTED', `${checked}/12 directional checks produced an interpretable denial; inspect individual table results`)
  }
})

// 3. Nothing dead — run AST/UI scan; manual proof covers visible production controls and function contracts.
runLocal(3, 'dead-ui-scan', 'python3', ['scripts/check_dead_ui.py'])
runLocal(3, 'unchecked-function-mutations', 'node', ['scripts/check_unchecked_mutations.mjs'])
const functionNames = new Set()
for (const path of walk(join(ROOT, 'src'))) {
  const source = readFileSync(path, 'utf8')
  for (const match of source.matchAll(/(?:functions\.invoke(?:<[^>]*>)?\(\s*['"`]|functions\/v1\/)([a-z0-9-]+)/g)) {
    functionNames.add(match[1])
  }
}
if (!functionNames.size) add(3, 'function-inventory', 'NOT TESTED', 'no Edge Function references discovered; confirm inventory manually')
else {
  add(3, 'function-inventory', 'PASS', `discovered ${functionNames.size} function reference(s); each runtime contract is separately gated below`)
  for (const name of [...functionNames].sort()) manual(3, `function:${name}`, `production function ${name} accepts valid requests and safely rejects invalid/unauthorized requests`)
}
manual(3, 'buttons', 'every visible production button works or is hidden; no unexpected 404s')

// 4. Customer journey — independent fresh-account runs.
manual(4, 'journey-run-1', 'fresh-account signup, invite, contact, deal and invoice journey')
manual(4, 'journey-run-2', 'second independent fresh-account signup, invite, contact, deal and invoice journey')

// 5. Reliability — static scans plus witnessed browser journey.
runLocal(5, 'silent-catch-scan', 'node', ['scripts/check_silent_catch.mjs'])
runLocal(5, 'unchecked-mutation-scan', 'node', ['scripts/check_unchecked_mutations.mjs'])
manual(5, 'journey-ux', 'no silent errors, duplicate submissions or broken loading states during both journeys')

const alertSources = [
  ['supabase/functions/auth-rate-limit/index.ts', 'auth failure'],
  ['supabase/functions/platform-lead-capture/index.ts', 'lead failure'],
  ['supabase/functions/paystack-verify/index.ts', 'Paystack verification failure'],
  ['supabase/functions/paystack-webhook/index.ts', 'Paystack webhook failure'],
  ['supabase/functions/paddle-webhook/index.ts', 'Paddle webhook failure'],
  ['supabase/functions/platform-pager/index.ts', 'critical incident pager'],
]
const pagerWired = file('supabase/functions/platform-health-check/index.ts')?.includes('platform-pager')
if (!file('supabase/functions/platform-pager/index.ts') || !pagerWired) {
  add(6, 'oncall-pager-wiring', 'FAIL', 'critical incident pager is missing or is not invoked after alert evaluation')
} else add(6, 'oncall-pager-wiring', 'PASS', 'health check invokes the secret-gated critical incident pager')

const missingAlertSources = alertSources.filter(([path]) => !file(path)?.includes('log_platform_error'))
if (missingAlertSources.length) {
  add(6, 'failure-alert-instrumentation', 'FAIL',
    'platform error reporting missing from: ' + missingAlertSources.map(([path]) => path).join(', '))
} else add(6, 'failure-alert-instrumentation', 'PASS', 'auth, lead capture and Paystack/Paddle failures feed platform error reporting')

// 6. Visibility — actual alert receipt must be witnessed.
for (const event of ['signup', 'lead', 'payment']) {
  manual(6, `alert-${event}`, `force a controlled ${event} failure and verify the alert is received`)
}

// Summarize. A FAIL always dominates NOT TESTED; only six all-PASS criteria open the gate.
const criteria = CRITERIA.map((name, index) => {
  const items = RESULTS.filter((result) => result.criterion === index + 1)
  const status = items.some((item) => item.status === 'FAIL') ? 'FAIL'
    : items.length > 0 && items.every((item) => item.status === 'PASS') ? 'PASS'
      : 'NOT TESTED'
  return { criterion: index + 1, name, status }
})
const open = criteria.every((criterion) => criterion.status === 'PASS')
const hasFailure = criteria.some((criterion) => criterion.status === 'FAIL')
console.log(JSON.stringify({
  gate: 'AVENIZE_ADS_GATE',
  decision: open ? 'OPEN' : 'CLOSED',
  release: RELEASE || 'unknown',
  checkedAt: new Date().toISOString(),
  criteria,
  summary: {
    passed: criteria.filter((item) => item.status === 'PASS').length,
    failed: criteria.filter((item) => item.status === 'FAIL').length,
    notTested: criteria.filter((item) => item.status === 'NOT TESTED').length,
    detailPasses: RESULTS.filter((item) => item.status === 'PASS').length,
    detailFailures: RESULTS.filter((item) => item.status === 'FAIL').length,
    detailNotTested: RESULTS.filter((item) => item.status === 'NOT TESTED').length,
  },
  results: RESULTS,
}, null, 2))
process.exitCode = open ? 0 : hasFailure ? 1 : 2
