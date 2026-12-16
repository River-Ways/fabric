#!/usr/bin/env node
import { existsSync, readFileSync, mkdirSync, writeFileSync } from 'node:fs'
import { dirname, resolve } from 'node:path'

const root = process.cwd()
const failures = []
const warnings = []
const checks = []

function check(id, ok, detail, severity = 'FAIL') {
  checks.push({ id, status: ok ? 'PASS' : severity, detail })
  if (!ok && severity === 'FAIL') failures.push({ id, detail })
  if (!ok && severity === 'WARNING') warnings.push({ id, detail })
}

function read(path) {
  const absolute = resolve(root, path)
  if (!existsSync(absolute)) return null
  return readFileSync(absolute, 'utf8')
}

const requiredFiles = [
  '.agents/AGENT_ENGINEERING_HARNESS.md',
  '.agents/skills/codebase-memory-skill/SKILL.md',
  'docs/OPEN_SOURCE_CAPABILITY_CONSTITUTION.md',
  'governance/AVENIZE-INTELLIGENCE-CONSTITUTION.md',
  'src/lib/avenizeCapabilityRegistry.ts',
  'package.json',
  '.github/workflows/ci.yml',
  '.github/workflows/production-browser-certification.yml',
]

for (const path of requiredFiles) {
  check(`file:${path}`, existsSync(resolve(root, path)), 'required harness control exists')
}

const pkgText = read('package.json')
let pkg = null
try { pkg = pkgText ? JSON.parse(pkgText) : null } catch { pkg = null }
check('package.json:parse', !!pkg, 'package.json is valid JSON')

const requiredScripts = [
  'typecheck',
  'lint',
  'test:unit',
  'test:e2e',
  'security:all',
  'avenize:ads-readiness',
  'avenize:design:intelligence',
]
for (const script of requiredScripts) {
  check(`package-script:${script}`, !!pkg?.scripts?.[script], 'required deterministic verification command is registered')
}

const registry = read('src/lib/avenizeCapabilityRegistry.ts') || ''
for (const capability of [
  'agent-harness',
  'browser-execution',
  'business-memory',
  'diagram-design',
  'scientific-research',
  'cybersecurity-review',
  'agent-context',
]) {
  check(`capability:${capability}`, registry.includes(`id: '${capability}'`), 'capability is registered in the Avenize source of truth')
}

const ci = read('.circleci/config.yml') || ''
const verifyJob = ci.slice(ci.indexOf('  verify:'), ci.indexOf('  deploy-production:'))
const pythonJob = ci.slice(ci.indexOf('  python-contracts:'), ci.indexOf('  verify:'))
check('ci:circleci-authority', /version:\s*2\.1/.test(ci) && verifyJob.length > 0, 'CircleCI owns the canonical source/build verification')
check(
  'ci:verification-is-unprivileged',
  !/context:\s*avenize-production|CLOUDFLARE_API_TOKEN/.test(verifyJob),
  'ordinary verification runs without production credentials',
)
for (const command of [
  'npm run typecheck',
  'npm run lint',
  'npm run test:unit',
  'npm run build',
  'npm run verify:cloudflare-config',
  'npm run verify:cloudflare-build',
]) {
  check(`ci:verify-command:${command}`, verifyJob.includes(command), 'CircleCI runs the required source/build regression gate')
}
check(
  'ci:python-contracts-parallel',
  pythonJob.includes('check_schema_drift.py') && pythonJob.includes('check_session_lifecycle.py') && pythonJob.includes('check_design_constitution.py'),
  'schema, session and design contracts run in the parallel Python job',
)
check(
  'ci:production-is-approved',
  /approve-production:[\s\S]*?type:\s*approval[\s\S]*?deploy-production:[\s\S]*?context:\s*avenize-production/.test(ci),
  'production deployment is behind a separate manual approval and protected context',
)

const browser = read('.github/workflows/production-browser-certification.yml') || ''
check('production-browser:manual-only', /on:\s*\n\s*workflow_dispatch:/.test(browser) && !/^\s+push:/m.test(browser), 'live browser certification is manual-only and cannot silently execute on push')
check('production-browser:read-only', /permissions:\s*\n\s*contents:\s*read/.test(browser), 'production browser certification has read-only repository permissions')

const harness = read('.agents/AGENT_ENGINEERING_HARNESS.md') || ''
for (const term of [
  'Orient → Trace → Plan → Implement → Test → Browser Verify → Security Verify → Diff Review → Deploy Verify → Record Evidence',
  'AI output is never proof of success',
  'SOURCE-CONFIRMED',
  'BROWSER-CONFIRMED',
  'SECURITY-CONFIRMED',
  'UNRESOLVED',
]) {
  check(`harness-contract:${term.slice(0,24)}`, harness.includes(term), 'harness contract contains the required evidence rule')
}

const output = {
  schema: 'avenize.agent-harness.v1',
  generated_at: new Date().toISOString(),
  verdict: failures.length ? 'FAIL' : 'PASS',
  checks,
  failures,
  warnings,
  evidence: {
    source_confirmed: checks.filter(c => c.status === 'PASS').map(c => c.id),
    unresolved: warnings.map(w => w.id),
  },
}

console.log(JSON.stringify(output, null, 2))

const outputFile = process.env.HARNESS_EVIDENCE_FILE
if (outputFile) {
  mkdirSync(dirname(resolve(root, outputFile)), { recursive: true })
  writeFileSync(resolve(root, outputFile), JSON.stringify(output, null, 2) + '\n')
}

if (failures.length) process.exit(1)
