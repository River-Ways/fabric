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
  'public/brand/avenize-mark-dark.svg',
  'public/brand/avenize-mark-light.svg',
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
const brandConstitution = read('src/styles/avenize-constitution.css')
const brandAsset = read('public/brand/avenize-mark.svg')
const brandAssetDark = read('public/brand/avenize-mark-dark.svg')
const brandAssetLight = read('public/brand/avenize-mark-light.svg')
const brandAssetMono = read('public/brand/avenize-mark-mono.svg')
const appMarkAssetsAreSelfContained = [brandAssetDark, brandAssetLight].every((asset) =>
  asset.includes('viewBox="0 0 1024 1024"') && asset.includes('data:image/jpeg;base64,')
)
const brandChecks = [
  ['canonical forest/parchment/obsidian/slate/emerald/gold tokens',
    brandConstitution.includes('--av-color-forest: #12372A') &&
    brandConstitution.includes('--av-color-parchment: #F5F1E6') &&
    brandConstitution.includes('--av-color-obsidian: #101614') &&
    brandConstitution.includes('--av-color-midnight-slate: #55615C') &&
    brandConstitution.includes('--av-color-electric-emerald: #0F7A55') &&
    brandConstitution.includes('--av-color-solar-gold: #D9A21B')],
  ['web mark supports approved brand/dark/light variants',
    brandMark.includes("variant?: 'brand' | 'dark' | 'light'") &&
    brandMark.includes('/brand/avenize-mark-dark.svg') &&
    brandMark.includes('/brand/avenize-mark-light.svg')],
  ['canonical app mark assets are self-contained',
    appMarkAssetsAreSelfContained &&
    brandAssetDark.includes('Avenize forest-background app mark') &&
    brandAssetLight.includes('Avenize parchment-background app mark')],
  ['primary SVG wordmark is lowercase forest text',
    brandAsset.includes('viewBox="0 0 260 64"') &&
    brandAsset.includes('<text') &&
    brandAsset.includes('>avenize</text>') &&
    brandAsset.includes('#12372A')],
  ['monochrome SVG wordmark is currentColor',
    brandAssetMono.includes('fill="currentColor"') &&
    brandAssetMono.includes('>avenize</text>')],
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

// Public authentication surfaces use the lowercase text-only wordmark.
// The app monogram is reserved for icons and secondary placements.
const legacyMark = /\blogoText\b|>A<\/Text>|styles\.logo\b|<span>Avenize<\/span>/.test(loginSurface)
const usesTextWordmark = /<span[^>]*>\s*avenize\s*<\/span>/.test(loginSurface)
const legacyMarkOk = !legacyMark && usesTextWordmark && !loginSurface.includes('AvenizeMark')
console.log((legacyMarkOk ? 'PASS' : 'FAIL') + ' login uses lowercase text-only wordmark')
if (!legacyMarkOk) failures.push('login-text-wordmark')

const loginSemantics = loginSurface.includes('aria-label="Email"') &&
  loginSurface.includes('aria-label="Password"') &&
  loginSurface.includes('role="alert"') &&
  loginSurface.includes('aria-busy={loading}')
console.log((loginSemantics ? 'PASS' : 'FAIL') + ' login interaction semantics')
if (!loginSemantics) failures.push('login-semantics')


const indexHtml = read('index.html')
const manifestJson = read('public/manifest.json')
const metadataChecks = [
  ['Apple touch icon uses canonical light app mark', indexHtml.includes('<link rel="apple-touch-icon" href="/brand/avenize-mark-light.svg" />')],
  ['Organization schema uses canonical lowercase wordmark', indexHtml.includes('"logo":"https://avenize.com/logo.svg"')],
  ['HTML theme color uses Avenize forest', indexHtml.includes('<meta name="theme-color" content="#12372A" />')],
  ['PWA theme uses Avenize forest', manifestJson.includes('"theme_color": "#12372A"')],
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
