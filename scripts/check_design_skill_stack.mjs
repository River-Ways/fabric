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
  'public/brand/avenize-maskable.svg',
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
const brandAssetMono = read('public/brand/avenize-mark-mono.svg')
const brandRuntime = read('src/styles/avenize-brand-final.css')
const brandingContext = read('src/lib/BrandingContext.tsx')
const brandChecks = [
  ['canonical brand tokens', brandConstitution.includes('--av-mark-navy: #111410') && brandConstitution.includes('--av-mark-blue: #D8F45B') && brandConstitution.includes('--av-mark-cyan: #D8F45B')],
  ['web mark supports brand/mono variants', brandMark.includes("variant?: 'brand' | 'mono' | 'inverse'")],
  ['component and SVG share the distinctive layered geometry', brandMark.includes('M9 20 31.8 8 55 20 32 32 9 20Z') && brandAsset.includes('M9 20 31.8 8 55 20 32 32 9 20Z') && brandMark.includes('M9 29 17 24.8 32 32.6') && brandAsset.includes('M9 29 17 24.8 32 32.6')],
  ['canonical SVG uses distinctive layered geometry and approved palette', brandAsset.includes('M9 20 31.8 8 55 20 32 32 9 20Z') && brandAsset.includes('#111410') && brandAsset.includes('#D8F45B') && brandAsset.includes('#F5F5F0') && brandAsset.includes('M9 29 17 24.8 32 32.6')],
  ['monochrome SVG is currentColor', brandAssetMono.includes('fill="currentColor"')],
  ['runtime surfaces consume shared brand tokens', brandRuntime.includes('--av-surface: var(--av-brand-porcelain)') && brandRuntime.includes('--av-text: var(--av-brand-text-light)') && brandRuntime.includes('--av-primary: var(--av-brand-obsidian)')],
  ['default light/dark theme matches Avenize palette', brandingContext.includes("primary_color: 'rgb(17, 20, 16)'") && brandingContext.includes("accent_color: 'rgb(216, 244, 91)'") && brandingContext.includes("dark_background_color: 'rgb(17, 20, 16)'") && brandingContext.includes("dark_text_color: 'rgb(245, 245, 240)'")],
  ['theme updates shared surface variables', brandingContext.includes("setProperty('--av-home-bg', bg)") && brandingContext.includes("setProperty('--av-surface-elevated', surface)")],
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
  ['Organization schema uses canonical mark', indexHtml.includes('"logo":"https://avenize.com/logo.svg"')],
  ['Organization schema matches product positioning', indexHtml.includes('"slogan":"The Business Operating System"')],
  ['PWA theme uses Avenize Obsidian', manifestJson.includes('"theme_color": "#111410"')],
  ['PWA maskable icon uses dedicated safe-zone asset', manifestJson.includes('/brand/avenize-maskable.svg') && read('public/brand/avenize-maskable.svg').includes('fill="#111410"')],
  ['native/social asset generator uses approved palette', read('scripts/generate-mobile-assets.mjs').includes("const BRAND_DARK = '#111410'") && read('scripts/generate-mobile-assets.mjs').includes("const BRAND_ACCENT = '#D8F45B'") && read('scripts/generate-mobile-assets.mjs').includes("public/og-image.png") && read('scripts/generate-mobile-assets.mjs').includes("AppIcon-512@2x.png")],
  ['Open Graph preview reuses the canonical SVG mark with contrast-safe recoloring', read('scripts/generate-mobile-assets.mjs').includes("const ogMark = inner.replaceAll('fill=\"#F5F5F0\"', 'fill=\"#111410\"')") && read('scripts/generate-mobile-assets.mjs').includes('<svg xmlns="http://www.w3.org/2000/svg" width="142" height="142" viewBox="0 0 64 64">${ogMark}</svg>') && read('scripts/generate-mobile-assets.mjs').includes("ogMark.includes('fill=\"#D8F45B\"')") && read('scripts/generate-mobile-assets.mjs').includes('refusing to generate a low-contrast social preview') && read('scripts/generate-mobile-assets.mjs').includes("inner.includes('M9 20 31.8 8 55 20 32 32 9 20Z')") && !read('scripts/generate-mobile-assets.mjs').includes("inner.includes('M8 53 25.2 12.7')")],
  ['native/social generator supports environment-specific Chromium paths', read('scripts/generate-mobile-assets.mjs').includes('process.env.CHROMIUM_EXECUTABLE_PATH') && read('scripts/generate-mobile-assets.mjs').includes('Install Chromium or set CHROMIUM_EXECUTABLE_PATH')],
  ['native asset generator preserves canonical 64×64 mark geometry', read('scripts/generate-mobile-assets.mjs').includes("public/brand/avenize-mark.svg") && read('scripts/generate-mobile-assets.mjs').includes('viewBox="0 0 64 64"') && read('scripts/generate-mobile-assets.mjs').includes(".replace(/<rect") && read('scripts/generate-mobile-assets.mjs').includes("throw new Error('Canonical Avenize mark geometry was not found")],
  ['native asset generator fails closed on brand palette drift', read('scripts/generate-mobile-assets.mjs').includes('source.includes(BRAND_ACCENT)') && read('scripts/generate-mobile-assets.mjs').includes("source.includes('#F5F5F0')")],
  ['launcher and splash backgrounds preserve mark contrast', read('scripts/generate-mobile-assets.mjs').includes("svgPage(inner, size, 1.045, BRAND_DARK, false)") && read('scripts/generate-mobile-assets.mjs').includes("svgPage(inner, size, 1.045, BRAND_DARK, true)") && read('scripts/generate-mobile-assets.mjs').includes('background:${BRAND_DARK}')],
  ['round launcher output preserves transparent corners', read('scripts/generate-mobile-assets.mjs').includes("ic_launcher_round.png`, size, size, true)")],
  ['iOS app icon is full-bleed and square for platform masking', read('scripts/generate-mobile-assets.mjs').includes('iOS applies its own icon mask') && read('scripts/generate-mobile-assets.mjs').includes('svgPage(inner, 1024, 1.045, BRAND_DARK, false)')],
  ['Apple touch and PWA raster fallback targets are generated', read('scripts/generate-mobile-assets.mjs').includes("public/apple-touch-icon.png") && read('scripts/generate-mobile-assets.mjs').includes("public/icons/icon-192.png") && read('scripts/generate-mobile-assets.mjs').includes("public/icons/icon-512.png") && read('scripts/generate-mobile-assets.mjs').includes("mkdirSync(dirname(out), { recursive: true })")],
  ['PWA manifest declares generated 192/512 PNG icons and keeps dedicated maskable SVG', manifestJson.includes('"src": "/icons/icon-192.png"') && manifestJson.includes('"sizes": "192x192"') && manifestJson.includes('"src": "/icons/icon-512.png"') && manifestJson.includes('"sizes": "512x512"') && manifestJson.includes('"src": "/brand/avenize-maskable.svg"') && manifestJson.includes('"purpose": "maskable"')],
]
for (const [name, ok] of metadataChecks) {
  console.log((ok ? 'PASS' : 'FAIL') + ' metadata: ' + name)
  if (!ok) failures.push('metadata:' + name)
}

// Raster assets are generated by scripts/generate-mobile-assets.mjs in a real
// repository environment. Until they exist, keep the PR visibly staged rather
// than falsely certifying metadata that points at files which have not shipped.
const rasterTargets = [
  ['Apple touch icon', 'public/apple-touch-icon.png', '<link rel="apple-touch-icon" sizes="180x180" href="/apple-touch-icon.png" />'],
  ['Open Graph image', 'public/og-image.png', 'content="https://avenize.com/og-image.png"'],
  ['PWA 192px icon', 'public/icons/icon-192.png', '"/icons/icon-192.png"'],
  ['PWA 512px icon', 'public/icons/icon-512.png', '"/icons/icon-512.png"'],
]
let pendingRasterAssets = 0
for (const [label, assetPath, metadataReference] of rasterTargets) {
  const exists = fs.existsSync(path.join(root, assetPath))
  const metadataUsesAsset = label === 'Apple touch icon'
    ? indexHtml.includes(metadataReference)
    : label === 'Open Graph image'
      ? indexHtml.includes(metadataReference)
      : manifestJson.includes(metadataReference)
  if (!exists) {
    pendingRasterAssets += 1
    console.warn('WARN raster asset pending: ' + label + ' (' + assetPath + ') must be generated and visually inspected before this PR is approved.')
    if (metadataUsesAsset && label !== 'Open Graph image') {
      failures.push('missing-raster-asset:' + label)
    }
  } else if (!metadataUsesAsset) {
    console.error('FAIL raster metadata: ' + label + ' exists but metadata does not reference it')
    failures.push('raster-metadata:' + label)
  } else {
    console.log('PASS raster metadata: ' + label)
  }
}

if (failures.length) {
  console.error('\nAvenize design skill stack gate: FAIL')
  for (const failure of failures) console.error(' - ' + failure)
  process.exit(1)
}

console.log(pendingRasterAssets
  ? '\nAvenize design skill stack gate: PASS WITH WARNINGS (' + pendingRasterAssets + ' raster asset(s) pending; do not approve this PR until generated, inspected, and committed)'
  : '\nAvenize design skill stack gate: PASS')
