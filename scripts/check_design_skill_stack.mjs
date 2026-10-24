#!/usr/bin/env node
import fs from 'node:fs'
import path from 'node:path'

const root = process.cwd()
const read = (p) => fs.readFileSync(path.join(root, p), 'utf8')
const failures = []

const requiredFiles = [
  'components.json',
  'docs/design/AVENIZE_DESIGN_SKILL_STACK.md',
  'docs/design/AVENIZE_DESIGN_SKILL_CAPABILITY_MATRIX.md',
  'docs/design/AVENIZE_DESIGN_SKILL_SETUP.md',
  '.agents/skills/avenize-design-intelligence/SKILL.md',
  '.agents/skills/taste-skill/SKILL.md',
  'scripts/check_design_intelligence.mjs',
  'src/components/PremiumMotion.tsx',
  'src/components/ui/avenize-primitives.tsx',
  'src/components/AvenizeState.tsx',
  'src/pages/Login.tsx',
  'public/logo.svg',
  'public/brand/avenize-mark.svg',
  'public/brand/avenize-mark-mono.svg',
]

for (const file of requiredFiles) {
  const ok = fs.existsSync(path.join(root, file))
  console.log((ok ? 'PASS' : 'FAIL') + ' file: ' + file)
  if (!ok) failures.push(file)
}

const stack = read('docs/design/AVENIZE_DESIGN_SKILL_STACK.md')
const matrix = read('docs/design/AVENIZE_DESIGN_SKILL_CAPABILITY_MATRIX.md')
const intelligence = read('.agents/skills/avenize-design-intelligence/SKILL.md')
const setup = read('docs/design/AVENIZE_DESIGN_SKILL_SETUP.md')
const motion = read('src/components/PremiumMotion.tsx')
const loginSurface = read('src/pages/Login.tsx')
const components = read('components.json')
const states = read('src/components/AvenizeState.tsx')
const constitution = read('AVENIZE-DESIGN-CONSTITUTION.md')

for (const lens of ['Impeccable','Taste Skill','UI/UX Pro Max','Awesome Claude Design','Design Motion Principles','Design MD Chrome','Emil Kowalski','shadcn/ui','interaction-design','interface-design','web-design-guidelines']) {
  const ok = stack.includes(lens) && matrix.includes(lens) && intelligence.includes(lens)
  console.log((ok ? 'PASS' : 'FAIL') + ' lens: ' + lens)
  if (!ok) failures.push('lens:' + lens)
}

for (const rule of ['Legacy-zero rule','Mandatory normalization','Browser verification','reduced-motion']) {
  const hay = stack + intelligence + matrix + constitution
  const ok = hay.toLowerCase().includes(rule.toLowerCase())
  console.log((ok ? 'PASS' : 'FAIL') + ' rule: ' + rule)
  if (!ok) failures.push('rule:' + rule)
}

const brandMark = read('src/components/AvenizeMark.tsx')
const brandConstitution = read('src/styles/avenize-design-constitution.css')
const brandAsset = read('public/logo.svg')
const brandAssetMono = read('public/brand/avenize-mark-mono.svg')
const brandChecks = [
  ['canonical brand tokens', brandConstitution.includes('--av-mark-navy: #0B1F44') && brandConstitution.includes('--av-mark-blue: #086CFF') && brandConstitution.includes('--av-mark-cyan: #0ED7FF')],
  ['web mark supports brand/mono variants', brandMark.includes("variant?: 'brand' | 'mono'")],
  ['canonical SVG uses approved geometry', brandAsset.includes('M7 18 32 4') && brandAsset.includes('#0B1F44') && brandAsset.includes('#086CFF') && brandAsset.includes('#0ED7FF')],
  ['monochrome SVG is currentColor', brandAssetMono.includes('fill="currentColor"')],
]
for (const [name, ok] of brandChecks) {
  console.log((ok ? 'PASS' : 'FAIL') + ' brand: ' + name)
  if (!ok) failures.push('brand:' + name)
}


const externalSkillChecks = [
  ['UI/UX Pro Max source recorded', setup.includes('nextlevelbuilder/ui-ux-pro-max-skill')],
  ['Awesome Claude Design source recorded', setup.includes('VoltAgent/awesome-claude-design')],
  ['Design Motion Principles source recorded', setup.includes('kylezantos/design-motion-principles')],
  ['Design MD Chrome source recorded', setup.includes('bergside/design-md-chrome')],
  ['third-party SkillSpector gate documented', setup.includes('SkillSpector') && setup.includes('Do not install if SkillSpector is unavailable')],
  ['manual-only Chrome extension handling documented', setup.includes('Install it manually only if needed') && setup.includes('not an Avenize runtime dependency')],
  ['activation routing exists', stack.includes('## Activation routing') && intelligence.includes('## Activation routing')],
]
for (const [name, ok] of externalSkillChecks) {
  console.log((ok ? 'PASS' : 'FAIL') + ' external skill: ' + name)
  if (!ok) failures.push('external-skill:' + name)
}

// A blank line inside a markdown table silently orphans every row after it:
// the rows render as literal pipe text and lose their header. The five new
// resource rows were split off this way, so guard the structure, not just the
// presence of the names.
const markdownTables = [
  ['docs/design/AVENIZE_DESIGN_SKILL_STACK.md', stack],
  ['docs/design/AVENIZE_DESIGN_SKILL_CAPABILITY_MATRIX.md', matrix],
  ['docs/design/AVENIZE_DESIGN_SKILL_SETUP.md', setup],
]
for (const [file, text] of markdownTables) {
  const lines = text.split('\n')
  const orphans = []
  for (let i = 1; i < lines.length; i++) {
    if (!lines[i].startsWith('|')) continue
    if (lines[i - 1].trim() !== '') continue
    let j = i - 2
    while (j >= 0 && lines[j].trim() === '') j--
    if (j >= 0 && lines[j].startsWith('|')) orphans.push(i + 1)
  }
  const ok = orphans.length === 0
  console.log((ok ? 'PASS' : 'FAIL') + ' tables not split by blank lines: ' + file)
  if (!ok) failures.push('table-split:' + file + ':L' + orphans.join(','))
}

// Install instructions must match what upstream actually documents. A command
// that does not exist upstream installs nothing (or the wrong thing), which is
// worse than no instructions because it looks authoritative.
const installChecks = [
  ['UI/UX Pro Max uses the upstream CLI installer', setup.includes('ui-ux-pro-max-cli') && setup.includes('uipro init')],
  ['UI/UX Pro Max does not claim a generic npx skills install', !setup.includes('npx skills add nextlevelbuilder/ui-ux-pro-max-skill')],
  ['Design Motion Principles uses its documented npx skills command', setup.includes('npx skills add kylezantos/design-motion-principles')],
]
for (const [name, ok] of installChecks) {
  console.log((ok ? 'PASS' : 'FAIL') + ' install: ' + name)
  if (!ok) failures.push('install:' + name)
}

const shadcnChecks = [
  ['shadcn project config', components.includes('"style": "new-york"') && components.includes('"iconLibrary": "lucide"')],
  ['canonical component registry', fs.existsSync(path.join(root,'scripts/ui_constitution_registry.json'))],
  ['semantic token button contract', read('src/components/ui/button.tsx').includes('var(--av-primary)')],
]
for (const [name, ok] of shadcnChecks) {
  console.log((ok ? 'PASS' : 'FAIL') + ' shadcn: ' + name)
  if (!ok) failures.push('shadcn:' + name)
}

const stateKinds = ['loading','first-use','empty','refreshing','saving','success','error','partial','offline','permission','not-found','no-results']
for (const state of stateKinds) {
  const ok = states.includes("'" + state + "'")
  if (!ok) failures.push('state:' + state)
}
console.log((stateKinds.every(s => states.includes("'" + s + "'")) ? 'PASS' : 'FAIL') + ' interaction state vocabulary')

const motionCleanup = motion.includes('removeEventListener') && motion.includes('ctx.add')
console.log((motionCleanup ? 'PASS' : 'FAIL') + ' motion listener cleanup')
if (!motionCleanup) failures.push('motion-listener-cleanup')

// The retired Expo login used a text/letter mark. The canonical login surface must
// render AvenizeMark and must not reintroduce a lettered or styled-text logo.
const legacyMark = /\blogoText\b|>A<\/Text>|styles\.logo\b/.test(loginSurface)
const usesCanonicalMark = loginSurface.includes('AvenizeMark')
const legacyMarkOk = !legacyMark && usesCanonicalMark
console.log((legacyMarkOk ? 'PASS' : 'FAIL') + ' login uses canonical mark, no legacy letter mark')
if (!legacyMarkOk) failures.push('login-canonical-mark')

const loginSemantics = loginSurface.includes('aria-label="Email"') &&
  loginSurface.includes('aria-label="Password"') &&
  loginSurface.includes('role="alert"') &&
  loginSurface.includes('aria-busy={loading}')
console.log((loginSemantics ? 'PASS' : 'FAIL') + ' login interaction semantics')
if (!loginSemantics) failures.push('login-semantics')


const indexHtml = read('index.html')
const manifestJson = read('public/manifest.json')
const metadataChecks = [
  ['Apple touch icon uses canonical mark', indexHtml.includes('<link rel="apple-touch-icon" href="/logo.svg" />')],
  ['Organization schema uses canonical mark', indexHtml.includes('"logo":"https://avenize.com/logo.svg"')],
  ['PWA theme uses Avenize navy', manifestJson.includes('"theme_color": "#0B1F44"')],
  ['PWA no longer references legacy icon PNGs', !manifestJson.includes('/icons/icon-')],
]
for (const [name, ok] of metadataChecks) {
  console.log((ok ? 'PASS' : 'FAIL') + ' metadata: ' + name)
  if (!ok) failures.push('metadata:' + name)
}

if (failures.length) {
  console.error('\nAvenize design skill stack gate: FAIL')
  for (const failure of failures) console.error(' - ' + failure)
  process.exit(1)
}

console.log('\nAvenize design skill stack gate: PASS')
