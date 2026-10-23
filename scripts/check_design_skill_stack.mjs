#!/usr/bin/env node
import fs from 'node:fs'
import path from 'node:path'
import { execFileSync } from 'node:child_process'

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
  'public/apple-touch-icon.png',
  'public/icons/icon-192.png',
  'public/icons/icon-512.png',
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
const markPaths = [...read('public/brand/avenize-mark.svg').matchAll(/<path d="([^"]+)"/g)].map(m => m[1])
const pngSize = (file, expected) => {
  const buf = fs.readFileSync(path.join(root, file))
  return buf.length >= 24 && buf.subarray(0, 8).equals(Buffer.from([137,80,78,71,13,10,26,10]))
    && buf.readUInt32BE(16) === expected && buf.readUInt32BE(20) === expected
}
const brandChecks = [
  ['neon-lime Obsidian mark tokens', brandConstitution.includes('--av-mark-obsidian: #0B0F0D') && brandConstitution.includes('--av-mark-lime: #D9F319')],
  ['web mark supports brand/inverse/mono variants', brandMark.includes("variant?: 'brand' | 'inverse' | 'mono'")],
  ['React and SVG paths use same four-panel geometry', markPaths.length === 4 && markPaths.every(p => brandMark.includes(p))],
  ['tile SVG uses Obsidian and lime', brandAsset.includes('#0B0F0D') && brandAsset.includes('#D9F319') && !brandAsset.includes('#086CFF')],
  ['monochrome SVG is currentColor', brandAssetMono.includes('fill="currentColor"')],
  ['Apple touch icon is a real 180x180 PNG', pngSize('public/apple-touch-icon.png', 180)],
  ['PWA icons are real PNGs', pngSize('public/icons/icon-192.png', 192) && pngSize('public/icons/icon-512.png', 512)],
  ['iOS asset generator follows the shared mark', read('scripts/generate-mobile-assets.mjs').includes('AppIcon-512@2x.png') && read('scripts/generate-mobile-assets.mjs').includes('splash-2732x2732.png')],
  ['Avenize default color theme uses real hex values', read('src/pages/BrandingSettings.tsx').includes("primary: '#0B0F0D'") && read('src/pages/BrandingSettings.tsx').includes('toColorInputValue(branding.primary_color')],
  ['login no longer uses blue first-party selection', !read('src/pages/Login.tsx').includes("primaryActive: '#2A5DB0'")],
  ['all marketing pages share lime social fallback', read('scripts/ensure-social-metadata.mjs').includes('icons/icon-512.png') && !read('scripts/ensure-social-metadata.mjs').includes('og-image.png')],
  ['marketing has no letterform placeholder', !read('public/marketing/index.html').includes('<span class="product-avatar" aria-hidden="true">A</span>') && !read('public/marketing/index.html').includes('<span class="center-mark">A</span>')],
  ['public hero uses Obsidian/lime and readable text', read('public/discovery.css').includes('.avenize-home .home-hero h1{color:#F5F5F0}') && read('public/discovery.css').includes('.avenize-home .home-hero h1 span{color:#D9F319}')],
  ['legacy blue and gold base palette retired', !read('src/styles/avenize-brand.css').includes('#081833') && read('src/styles/avenize-brand.css').includes('--av-accent:#4F6709')],
  ['marketing/social text receives neutral typeface', read('public/avenize-bootstrap.css').includes('Hanken Grotesk Variable') && read('public/discovery.css').includes('Hanken Grotesk Variable')],

  ['tenant favicon fallback restores first-party Avenize icon', read('src/lib/BrandingContext.tsx').includes("branding.favicon_url || '/favicon.svg'")],
  ['branding autosave uses fresh snapshot and workspace guard', read('src/lib/BrandingContext.tsx').includes('const snapshot = brandingRef.current') && read('src/lib/BrandingContext.tsx').includes('businessIdRef.current === targetBusiness')],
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
  ['Apple touch icon matches raster asset', indexHtml.includes('sizes="180x180" href="/apple-touch-icon.png"')],
  ['Organization schema uses canonical mark', indexHtml.includes('"logo":"https://avenize.com/logo.svg"')],
  ['PWA theme uses Obsidian', manifestJson.includes('"theme_color": "#0B0F0D"')],
  ['PWA icon points to real 192 and 512 PNGs', manifestJson.includes('/icons/icon-192.png') && manifestJson.includes('/icons/icon-512.png')],
  ['PWA maskable icon uses separate safe-zone SVG', manifestJson.includes('/brand/avenize-maskable.svg')],
]
for (const [name, ok] of metadataChecks) {
  console.log((ok ? 'PASS' : 'FAIL') + ' metadata: ' + name)
  if (!ok) failures.push('metadata:' + name)
}

// Image dimensions alone are insufficient: validate PNG CRC and deflate stream.
try {
  execFileSync(process.execPath, ['scripts/check_brand_png_integrity.mjs'], { cwd: root, stdio: 'inherit' })
} catch {
  failures.push('brand:decoded-png-integrity')
}

if (failures.length) {
  console.error('\nAvenize design skill stack gate: FAIL')
  for (const failure of failures) console.error(' - ' + failure)
  process.exit(1)
}

console.log('\nAvenize design skill stack gate: PASS')
