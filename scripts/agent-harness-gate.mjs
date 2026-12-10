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
  'docs/engineering/AVENIZE-ENGINEERING-DELIVERY-SYSTEM.md',
  'docs/engineering/CONTINUOUS-EXECUTION-AND-TOOL-ADOPTION.md',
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

const ci = read('.github/workflows/ci.yml') || ''
check('ci:read-only', /permissions:\s*\n\s*contents:\s*read/.test(ci), 'canonical CI does not receive repository write permission')
for (const job of ['typecheck:', 'lint:', 'unit-tests:', 'build:', 'e2e-tests:']) {
  check(`ci-job:${job}`, ci.includes(job), 'canonical CI contains the expected verification gate')
}
check(
  'ci:build-depends-on-gates',
  /needs:\s*\[[^\]]*agent-harness[^\]]*typecheck[^\]]*lint[^\]]*unit-tests[^\]]*/.test(ci),
  'build is downstream of deterministic verification gates including the agent harness',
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
  'FIX → VERIFY → INDEPENDENTLY VALIDATE → CERTIFY → CLOSE',
  'CircleCI parity is demonstrated and approved',
]) {
  check(`harness-contract:${term.slice(0,24)}`, harness.includes(term), 'harness contract contains the required evidence rule')
}


const delivery = read('docs/engineering/AVENIZE-ENGINEERING-DELIVERY-SYSTEM.md') || ''
for (const term of [
  'Test-driven development',
  'Pair programming and AI pairing',
  'Continuous integration',
  'CircleCI is the intended target CI platform',
  'no `.circleci/config.yml`',
  'independent validator',
  'The implementer cannot be the sole certifier',
  'Change failure and recovery rate',
  'Do not adopt SAFe roles, ceremonies or hierarchy by default',
]) {
  check(`delivery-contract:${term.slice(0,24)}`, delivery.includes(term), 'delivery system preserves the required XP/Agile practice')
}

const execution = read('docs/engineering/CONTINUOUS-EXECUTION-AND-TOOL-ADOPTION.md') || ''
for (const term of [
  '60-minute execution interval',
  'Blocker elimination protocol',
  'Parallel execution and integration',
  'Tool and library adoption policy',
  'Agent execution safety',
  'Evidence ledger schema',
  'Never work around a security',
]) {
  check(`continuous-execution:${term.slice(0,24)}`, execution.includes(term), 'continuous execution protocol preserves safe acceleration requirements')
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
