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
  'src/components/SarahChat.tsx',
  'src/components/AvenizeState.tsx',
  'AVENIZE-DESIGN-CONSTITUTION.md',
]
const missing = required.filter(file => !fs.existsSync(path.join(root, file)))
if (missing.length) {
  console.error('Missing redesign files:', missing.join(', '))
  process.exit(1)
}

const brand = fs.readFileSync(path.join(root, 'src/styles/avenize-brand.css'), 'utf8')
const redesign = fs.readFileSync(path.join(root, 'src/styles/avenize-design-constitution.css'), 'utf8')
const checks = [
  ['Hanken product font', /--av-font-product:\s*['"]Hanken Grotesk Variable['"]/i.test(fs.readFileSync(path.join(root, 'src/styles/avenize-visual-system.css'), 'utf8'))],
  ['design constitution wired', /avenize-design-constitution\.css/.test(brand)],
  ['mobile reduced motion', /prefers-reduced-motion/.test(redesign)],
  ['four-state classes', /av-state-loading/.test(redesign) && /av-state-error/.test(redesign) && /av-state-empty/.test(redesign)],
  ['Sarah product surface', /data-avenize-sarah/.test(fs.readFileSync(path.join(root, 'src/components/SarahChat.tsx'), 'utf8'))],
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
