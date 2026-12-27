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
  'AGENTS.md',
  'CLAUDE.md',
  '.cursor/rules/avenize.mdc',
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

const adoptedSkills = [
  'context-engineering',
  'code-review-and-quality',
  'debugging-and-error-recovery',
  'doubt-driven-development',
  'test-driven-development',
  'git-workflow-and-versioning',
  'planning-and-task-breakdown',
  'incremental-implementation',
  'avenize-security',
  'avenize-interface',
]
for (const skill of adoptedSkills) {
  const path = `.agents/skills/${skill}/SKILL.md`
  const content = read(path)
  check(`agent-skill:${skill}`, !!content, 'adopted upstream skill is present')
  if (content) {
    const frontmatterEnd = content.indexOf('\n---', 4)
    const hasFrontmatter = content.startsWith('---\n') && frontmatterEnd > 0
    const metadataLines = hasFrontmatter ? content.slice(4, frontmatterEnd).split('\n') : []
    const nameLine = metadataLines.find(line => /^name:\s*/.test(line))
    const declaredName = nameLine?.slice(nameLine.indexOf(':') + 1).trim().replace(/^['"]|['"]$/g, '')
    const descriptionLine = metadataLines.find(line => /^description:\s*\S/.test(line))
    check(`agent-skill-frontmatter:${skill}`, hasFrontmatter && declaredName === skill, 'skill frontmatter declares its canonical name')
    check(`agent-skill-description:${skill}`, !!descriptionLine, 'skill frontmatter includes a description')
  }
}
for (const path of [
  '.agents/skills/README.md',
  '.agents/skills/UPSTREAM-REFERENCES.md',
  '.agents/skills/ADDY-AGENT-SKILLS-LICENSE.txt',
  '.agents/skills/avenize-delivery/SKILL.md',
  '.agents/skills/avenize-security/SKILL.md',
  '.agents/skills/avenize-interface/SKILL.md',
]) {
  check(`agent-skill-governance:${path}`, !!read(path), 'adoption provenance, license and Avenize delivery overlay exist')
}
const skillReferences = read('.agents/skills/UPSTREAM-REFERENCES.md') || ''
check('agent-skills:pinned-upstream', /702dac3bb2282d8c88c003acb15070e21331cd08/.test(skillReferences), 'upstream skill source is pinned to an immutable commit')
const deliveryOverlay = read('.agents/skills/avenize-delivery/SKILL.md') || ''
check('agent-skills:avenize-release-sequence', /fix → verify → independently validate → certify → close/.test(deliveryOverlay), 'Avenize release evidence sequence is preserved')

const hostActivation = [
  ['AGENTS.md', '## Agent skill activation'],
  ['CLAUDE.md', '## 15. Agent skill activation'],
  ['.cursor/rules/avenize.mdc', '## Skill activation'],
]
for (const [path, heading] of hostActivation) {
  const content = read(path) || ''
  check(`host-skill-activation:${path}`, content.includes(heading) && content.includes('.agents/skills/'), 'agent host instructions explicitly require relevant skill loading')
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
