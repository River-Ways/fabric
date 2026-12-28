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
  'public/brand/avenize-mark-dark.svg',
  'public/brand/avenize-mark-light.svg',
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
const structuralMotionStyles = read('src/styles/avenize-design-constitution.css')
const visualMotionStyles = read('src/styles/avenize-visual-system.css')
const brandAsset = read('public/logo.svg')
const brandAssetMono = read('public/brand/avenize-mark-mono.svg')
const brandChecks = [
  ['canonical brand tokens', brandConstitution.includes('--av-color-forest: #12372A') && brandConstitution.includes('--av-color-electric-emerald: #0F7A55') && brandConstitution.includes('--av-color-solar-gold: #D9A21B')],
  ['web mark supports brand/dark/light variants', brandMark.includes("variant?: 'brand' | 'dark' | 'light'")],
  ['primary SVG is lowercase forest wordmark', brandAsset.includes('<title id="title">avenize</title>') && brandAsset.includes('#12372A') && !brandAsset.includes('<image') && !brandAsset.includes('AVENIZE')],
  ['monochrome SVG wordmark is currentColor', brandAssetMono.includes('currentColor') && brandAssetMono.includes('avenize')],
  ['app mark uses approved a-wave artwork', brandMark.includes('/brand/avenize-mark-dark.svg') && brandMark.includes('/brand/avenize-mark-light.svg')],
  ['app mark has no retired navy/blue/cyan palette', !/(#0B1F44|#086CFF|#0ED7FF)/i.test(brandMark)],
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

const motionCleanup = motion.includes('removeEventListener') &&
  motion.includes('removeInteractions.push') &&
  motion.includes('disposeMotion()')
console.log((motionCleanup ? 'PASS' : 'FAIL') + ' motion listener cleanup')
if (!motionCleanup) failures.push('motion-listener-cleanup')

const motionStyles = [brandConstitution, structuralMotionStyles, visualMotionStyles]
const motionDeclarations = motionStyles.flatMap((styles) =>
  [...styles.matchAll(/(?:transition(?:-[\\w-]+)?|animation(?:-[\\w-]+)?)\\s*:\\s*([^;}]+)/g)]
    .map((match) => match[1].trim())
)
const unapprovedMotionDurations = motionDeclarations.flatMap((declaration) =>
  [...declaration.matchAll(/(?:\\d*\\.?\\d+)(?:ms|s)\\b/g)]
    .map((match) => match[0])
    .filter((duration) => !['0ms', '1ms', '.01ms', '0.01ms'].includes(duration))
)
const unapprovedMotionEasing = motionDeclarations.filter((declaration) =>
  /cubic-bezier\\(|(?<![\\w-])(?:ease|ease-in|ease-out|ease-in-out|linear)(?![\\w-])/.test(declaration) &&
  !/var\\(--av-[\\w-]*ease/.test(declaration)
)
const motionTokenContract =
  brandConstitution.includes('--av-motion-feedback: 100ms') &&
  brandConstitution.includes('--av-motion-interaction: 200ms') &&
  brandConstitution.includes('--av-motion-structural: 280ms') &&
  brandConstitution.includes('--av-motion-emphasis: 360ms') &&
  brandConstitution.includes('--av-motion-scroll: 1050ms') &&
  brandConstitution.includes('--av-motion-loading: 1200ms') &&
  brandConstitution.includes('--av-motion-spinner: 640ms') &&
  motion.includes('motionSeconds(') &&
  motion.includes("getPropertyValue('--av-ease-standard')") &&
  motion.includes("preference.addEventListener('change', applyMotionPreference)") &&
  motion.includes("preference.addEventListener('change', start)") &&
  !/duration:\\s*0\\.\\d+/.test(motion) &&
  unapprovedMotionDurations.length === 0 &&
  unapprovedMotionEasing.length === 0
console.log((motionTokenContract ? 'PASS' : 'FAIL') + ' tokenized CSS/JS motion and live reduced-motion contract')
if (!motionTokenContract) {
  failures.push('motion-token-contract')
  for (const duration of unapprovedMotionDurations) console.error('  unapproved motion duration: ' + duration)
  for (const easing of unapprovedMotionEasing) console.error('  unapproved motion easing: ' + easing)
}

// The login surface uses the primary lowercase text-only wordmark.
// The secondary a-wave mark belongs to app-icon placements, not a permanent lockup.
const legacyMark = /\blogoText\b|>A<\/Text>|styles\.logo\b|>Avenize<\/span>|>AVENIZE<\/span>/.test(loginSurface)
const usesTextWordmark = loginSurface.includes('avenize') && !loginSurface.includes('AvenizeMark')
const legacyMarkOk = !legacyMark && usesTextWordmark
console.log((legacyMarkOk ? 'PASS' : 'FAIL') + ' login uses lowercase text-only wordmark, no legacy letter/icon lockup')
if (!legacyMarkOk) failures.push('login-canonical-wordmark')

const loginSemantics = loginSurface.includes('aria-label="Email"') &&
  loginSurface.includes('aria-label="Password"') &&
  loginSurface.includes('role="alert"') &&
  loginSurface.includes('aria-busy={loading}')
console.log((loginSemantics ? 'PASS' : 'FAIL') + ' login interaction semantics')
if (!loginSemantics) failures.push('login-semantics')


const indexHtml = read('index.html')
const manifestJson = read('public/manifest.json')
const metadataChecks = [
  ['Apple touch icon uses canonical mark', indexHtml.includes('<link rel="apple-touch-icon" href="/brand/avenize-mark-light.svg" />')],
  ['Organization schema uses canonical mark', indexHtml.includes('"logo":"https://avenize.com/logo.svg"')],
  ['PWA theme uses Avenize forest', manifestJson.includes('"theme_color": "#12372A"')],
  ['PWA uses approved a-wave app mark', manifestJson.includes('/brand/avenize-mark-dark.svg') && !manifestJson.includes('maskable')],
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
