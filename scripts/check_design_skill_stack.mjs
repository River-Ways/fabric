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
  '.agents/skills/avenize-design-intelligence/SKILL.md',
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
const motion = read('src/components/PremiumMotion.tsx')
const loginSurface = read('src/pages/Login.tsx')
const components = read('components.json')
const states = read('src/components/AvenizeState.tsx')
const constitution = read('AVENIZE-DESIGN-CONSTITUTION.md')

for (const lens of ['Impeccable','UI/UX Pro Max','Emil Kowalski','shadcn/ui','interaction-design','interface-design','web-design-guidelines']) {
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
const brandIdentity = read('AVENIZE-BRAND-CONSTITUTION.md')
const brandAsset = read('public/logo.svg')
const brandAssetStandalone = read('public/brand/avenize-mark.svg')
const brandAssetMono = read('public/brand/avenize-mark-mono.svg')
const approvedFourPartGeometry = [
  'M2.8 43.5',
  'M38.3 6.2',
  'M7.7 43.6',
  'M52.8 41.5',
]
const hasFourPartGeometry = (svg) => approvedFourPartGeometry.every((path) => svg.includes(path))
const brandChecks = [
  ['canonical Obsidian/Electric Lime tokens', brandConstitution.includes('--av-mark-obsidian: #08070C') && brandConstitution.includes('--av-mark-lime: #C9FA00') && brandIdentity.includes('`#08070C`') && brandIdentity.includes('`#C9FA00`')],
  ['brand constitution defines four-part mark', brandIdentity.includes('four-part geometric mark') && brandIdentity.includes('Electric Lime `#C9FA00` mark on Obsidian `#08070C`')],
  ['web mark supports brand/inverse/mono variants', brandMark.includes("variant?: 'brand' | 'inverse' | 'mono'") && hasFourPartGeometry(brandMark)],
  ['canonical app icon uses approved four-part geometry', hasFourPartGeometry(brandAsset) && brandAsset.includes('#08070C') && brandAsset.includes('#C9FA00')],
  ['standalone brand mark uses approved four-part geometry', hasFourPartGeometry(brandAssetStandalone) && brandAssetStandalone.includes('#C9FA00')],
  ['monochrome SVG is currentColor', hasFourPartGeometry(brandAssetMono) && brandAssetMono.includes('fill="currentColor"')],
]
for (const [name, ok] of brandChecks) {
  console.log((ok ? 'PASS' : 'FAIL') + ' brand: ' + name)
  if (!ok) failures.push('brand:' + name)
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
  ['PWA theme uses Avenize Obsidian', manifestJson.includes('"theme_color": "#08070C"')],
  ['Browser chrome uses Avenize Obsidian', indexHtml.includes('<meta name="theme-color" content="#08070C" />')],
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
