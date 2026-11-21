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
const redesign = fs.readFileSync(path.join(root, 'src/styles/avenize-design-constitution.css'), 'utf8')
const checks = [
  ['Hanken product font', /--av-font-product:\s*['"]Hanken Grotesk Variable['"]/i.test(fs.readFileSync(path.join(root, 'src/styles/avenize-visual-system.css'), 'utf8'))],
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
// Public marketing pages share one responsive shell. Focused utility pages
// (download and account deletion) intentionally keep their task-specific layout.
const walkFiles = (dir) => fs.readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
  const target = path.join(dir, entry.name)
  return entry.isDirectory() ? walkFiles(target) : [target]
})
const publicHtml = walkFiles(path.join(root, 'public')).filter((file) => file.endsWith('.html'))
const publicExceptions = new Set(['download/index.html', 'delete-account.html'])
const publicShellFailures = publicHtml.filter((file) => {
  const relative = path.relative(path.join(root, 'public'), file).split(path.sep).join('/')
  if (publicExceptions.has(relative)) return false
  const html = fs.readFileSync(file, 'utf8')
  return !/<header\b/i.test(html)
    || !/<nav\b/i.test(html)
    || !/<footer\b/i.test(html)
    || !/<meta\s+name=["']viewport["']/i.test(html)
    || !/href=["']\/discovery\.css["']/.test(html)
})
if (publicShellFailures.length) console.error('Public pages missing the shared responsive shell:', publicShellFailures.map((file) => path.relative(root, file)).join(', '))
checks.push(['public marketing shell consistency', publicShellFailures.length === 0])

const publicCss = fs.readFileSync(path.join(root, 'public/discovery.css'), 'utf8')
const packageConfig = JSON.parse(fs.readFileSync(path.join(root, 'package.json'), 'utf8'))
checks.push(['public Hanken stylesheet wired', /@import url\(['"]\/fonts\/hanken-grotesk\/wght\.css['"]\)/.test(publicCss)])
checks.push(['public Hanken assets prepared for dev and build', packageConfig.scripts.predev === 'node scripts/copy-public-hanken-font.mjs' && packageConfig.scripts.prebuild === 'node scripts/copy-public-hanken-font.mjs'])
const businessHome = fs.readFileSync(path.join(root, 'src/pages/BusinessHomeExperience.tsx'), 'utf8')
const commandCenter = fs.readFileSync(path.join(root, 'src/components/BusinessCommandCenter.tsx'), 'utf8')
checks.push(['business home loading and partial states', /finally\s*\{\s*if \(active\) setLoading\(false\)/.test(businessHome) && /loading=\{loading\}/.test(businessHome) && /partial=\{partial\}/.test(businessHome) && /Building your business picture/.test(commandCenter) && /Some information is unavailable/.test(commandCenter)])

const coreWorkflowPages = ['CRM.tsx', 'Leads.tsx', 'FinanceCenter.tsx', 'ProjectsNigeria.tsx']
const coreWorkflowStates = coreWorkflowPages.every((file) => {
  const source = fs.readFileSync(path.join(root, 'src/pages', file), 'utf8')
  return /AvenizeState/.test(source) && /kind=["']loading["']/.test(source) && /kind=["']error["']/.test(source)
})
checks.push(['core CRM, finance and project loading/error states', coreWorkflowStates])

const failures = checks.filter(([, ok]) => !ok)
for (const [name, ok] of checks) console.log((ok ? 'PASS' : 'FAIL') + ' ' + name)
if (failures.length) process.exit(1)
console.log('Avenize redesign closeout static gate: PASS')
