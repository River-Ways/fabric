import fs from 'node:fs'
import path from 'node:path'

const root = process.cwd()
const required = [
  'src/styles/avenize-design-constitution.css',
  'src/styles/avenize-brand.css',
  'src/pages/LandingCanonical.tsx',
  'src/pages/Onboarding.tsx',
  'src/pages/BusinessHomeExperience.tsx',
  'src/components/Shell.tsx',
  'src/pages/AskAvenize.tsx',
  'src/components/AvenizeState.tsx',
  'AVENIZE-DESIGN-CONSTITUTION.md',
]
const missing = required.filter(file => !fs.existsSync(path.join(root, file)))
const legacyPaths = ['src/pages/LandingEnhanced.tsx', 'src/pages/Landing.tsx']
const legacyBridge = 'src/main.tsx'
const legacyMissing = legacyPaths.filter(file => fs.existsSync(path.join(root, file)))
const mainSource = fs.readFileSync(path.join(root, legacyBridge), 'utf8')
const bridgePresent = mainSource.includes('MarketingLaunchBridge')
if (missing.length || legacyMissing.length || bridgePresent) {
  if (missing.length) console.error('Missing redesign files:', missing.join(', '))
  if (legacyMissing.length) console.error('Retired landing files still present:', legacyMissing.join(', '))
  if (bridgePresent) console.error('Retired MarketingLaunchBridge still wired in src/main.tsx')
  process.exit(1)
}

const brand = fs.readFileSync(path.join(root, 'src/styles/avenize-brand.css'), 'utf8')
const activeBrand = fs.readFileSync(path.join(root, 'src/styles/avenize-brand-final.css'), 'utf8')
const wordmark = fs.readFileSync(path.join(root, 'src/components/AvenizeMark.tsx'), 'utf8')
const redesign = fs.readFileSync(path.join(root, 'src/styles/avenize-design-constitution.css'), 'utf8')
const checks = [
  ['canonical typography roles', activeBrand.includes('--av-font-display: Fraunces') && activeBrand.includes('--av-font-sans: "Plus Jakarta Sans"') && activeBrand.includes('--av-font-numeric: "JetBrains Mono"')],
  ['forest-led palette', activeBrand.includes('--av-primary: #15382c') && activeBrand.includes('--av-home-bg: #f6f3ec') && activeBrand.includes('--av-success: #1b7f5c')],
  ['text-only lowercase wordmark', wordmark.includes('avenize-wordmark') && wordmark.includes('avenize') && !wordmark.includes('<svg')],
  ['design constitution wired', /avenize-design-constitution\.css/.test(brand)],
  ['mobile reduced motion', /prefers-reduced-motion/.test(redesign)],
  ['four-state classes', /av-state-loading/.test(redesign) && /av-state-error/.test(redesign) && /av-state-empty/.test(redesign)],
  // PR #393 removed the floating Sarah panel (a duplicate, shallower assistant)
  // and made AskAvenize the single canonical Sarah surface. The invariant is now
  // "one Sarah surface", so the retired component must stay gone.
  ['Sarah canonical surface', !fs.existsSync(path.join(root, 'src/components/SarahChat.tsx')) && fs.existsSync(path.join(root, 'src/pages/AskAvenize.tsx'))],
  ['home orientation surface', /data-avenize-home/.test(fs.readFileSync(path.join(root, 'src/pages/BusinessHomeExperience.tsx'), 'utf8'))],
  ['app shell surface', /data-avenize-shell/.test(fs.readFileSync(path.join(root, 'src/components/Shell.tsx'), 'utf8'))],
  ['complete state primitive', /type StateKind/.test(fs.readFileSync(path.join(root, 'src/components/AvenizeState.tsx'), 'utf8'))],
  ['complete state vocabulary', ['loading','first-use','empty','refreshing','saving','success','error','partial','offline','permission','not-found','no-results'].every((state) => fs.readFileSync(path.join(root, 'AVENIZE-DESIGN-CONSTITUTION.md'), 'utf8').includes(state))],
  ['UX constitution quality gate', /REMOVE BEFORE ADD/.test(fs.readFileSync(path.join(root, 'AVENIZE-DESIGN-CONSTITUTION.md'), 'utf8')) && /FINAL LAW/.test(fs.readFileSync(path.join(root, 'AVENIZE-DESIGN-CONSTITUTION.md'), 'utf8'))],
]
const failures = checks.filter(([, ok]) => !ok)
for (const [name, ok] of checks) console.log((ok ? 'PASS' : 'FAIL') + ' ' + name)
if (failures.length) process.exit(1)
console.log('Avenize redesign closeout static gate: PASS')
