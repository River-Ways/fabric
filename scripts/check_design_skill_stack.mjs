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
const brandAsset = read('public/logo.svg')
const brandAssetPrimary = read('public/brand/avenize-mark.svg')
const brandAssetMono = read('public/brand/avenize-mark-mono.svg')
const brandChecks = [
  ['canonical forest / gold aliases', brandConstitution.includes('--av-brand-navy: #15382c') && brandConstitution.includes('--av-brand-gold: #c9972c')],
  ['web component renders lowercase text wordmark', brandMark.includes("variant?: 'brand' | 'mono'") && brandMark.includes('avenize') && brandMark.includes('avenize-wordmark')],
  ['canonical SVG assets are text-only wordmarks', [brandAsset, brandAssetPrimary].every(asset => asset.includes('<text') && asset.includes('avenize') && !asset.includes('<path'))],
  ['monochrome SVG is text-only currentColor', brandAssetMono.includes('<text') && brandAssetMono.includes('fill="currentColor"') && !brandAssetMono.includes('<path')],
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

// Auth must use the canonical lowercase text-only wordmark, not an icon or letter mark.
const legacyMark = /\blogoText\b|>A<\/Text>|styles\.logo\b/.test(loginSurface)
const usesWordmark = loginSurface.includes('>avenize</span>') || loginSurface.includes('AvenizeMark')
const wordmarkOk = !legacyMark && usesWordmark
console.log((wordmarkOk ? 'PASS' : 'FAIL') + ' login uses lowercase text-only wordmark')
if (!wordmarkOk) failures.push('login-wordmark')

const loginSemantics = loginSurface.includes('aria-label="Email"') &&
  loginSurface.includes('aria-label="Password"') &&
  loginSurface.includes('role="alert"') &&
  loginSurface.includes('aria-busy={loading}')
console.log((loginSemantics ? 'PASS' : 'FAIL') + ' login interaction semantics')
if (!loginSemantics) failures.push('login-semantics')


const indexHtml = read('index.html')
const manifestJson = read('public/manifest.json')
const metadataChecks = [
  ['Apple touch icon uses canonical wordmark', indexHtml.includes('<link rel="apple-touch-icon" href="/logo.svg" />')],
  ['Organization schema uses canonical wordmark', indexHtml.includes('"logo":"https://avenize.com/logo.svg"')],
  ['PWA theme uses Avenize forest green', manifestJson.includes('"theme_color": "#15382c"')],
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
