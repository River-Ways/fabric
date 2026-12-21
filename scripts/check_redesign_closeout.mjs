import fs from 'node:fs'
import path from 'node:path'

const root = process.cwd()
const required = [
  'AVENIZE-CONSTITUTION.md',
  'src/styles/avenize-constitution.css',
  'src/styles/avenize-brand.css',
  'src/styles/avenize.css',
  'src/pages/LandingCanonical.tsx',
  'src/pages/Onboarding.tsx',
  'src/pages/BusinessHomeExperience.tsx',
  'src/components/Shell.tsx',
  'src/pages/AskAvenize.tsx',
  'src/components/AvenizeState.tsx',
]
const missing = required.filter(file => !fs.existsSync(path.join(root, file)))
const retired = [
  'AVENIZE-DESIGN-CONSTITUTION.md',
  'AVENIZE-BRAND-CONSTITUTION.md',
  'docs/constitution/AVENIZE_DESIGN_CONSTITUTION.md',
  'src/styles/avenize-design-constitution.css',
  'src/styles/avenize-brand-final.css',
  'src/styles/app-brand-overrides.css',
]
const remaining = retired.filter(file => fs.existsSync(path.join(root, file)))
const legacyPaths = ['src/pages/LandingEnhanced.tsx', 'src/pages/Landing.tsx']
const legacyPresent = legacyPaths.filter(file => fs.existsSync(path.join(root, file)))
const mainSource = fs.readFileSync(path.join(root, 'src/main.tsx'), 'utf8')
const entry = fs.readFileSync(path.join(root, 'src/styles/avenize.css'), 'utf8')
const alias = fs.readFileSync(path.join(root, 'src/styles/avenize-brand.css'), 'utf8')
const tokens = fs.readFileSync(path.join(root, 'src/styles/avenize-constitution.css'), 'utf8')
const stateSource = fs.readFileSync(path.join(root, 'src/components/AvenizeState.tsx'), 'utf8')
const checks = [
  ['single runtime entrypoint', mainSource.includes("./styles/avenize.css")],
  ['canonical token layer imported last', entry.trimEnd().endsWith('@import "./avenize-constitution.css";')],
  ['brand compatibility alias delegates only', alias.trim() === '/* Compatibility entrypoint only. The single source of truth is avenize-constitution.css. */\n@import "./avenize-constitution.css";'],
  ['reduced-motion contract', /prefers-reduced-motion/.test(tokens)],
  ['focus visibility contract', /:focus-visible/.test(tokens)],
  ['shared error/success/warning states', ['.av-state-error','.av-state-success','.av-state-warning'].every(rule => tokens.includes(rule))],
  ['complete state vocabulary', ['loading','first-use','empty','refreshing','saving','success','error','partial','offline','permission','not-found','no-results'].every(state => stateSource.includes("'" + state + "'"))],
  ['Sarah canonical surface', !fs.existsSync(path.join(root, 'src/components/SarahChat.tsx')) && fs.existsSync(path.join(root, 'src/pages/AskAvenize.tsx'))],
  ['home orientation surface', /data-avenize-home/.test(fs.readFileSync(path.join(root, 'src/pages/BusinessHomeExperience.tsx'), 'utf8'))],
  ['app shell surface', /data-avenize-shell/.test(fs.readFileSync(path.join(root, 'src/components/Shell.tsx'), 'utf8'))],
]
for (const [name, ok] of checks) console.log((ok ? 'PASS' : 'FAIL') + ' ' + name)
if (missing.length || remaining.length || legacyPresent.length || checks.some(([,ok]) => !ok)) {
  if (missing.length) console.error('Missing required files:', missing.join(', '))
  if (remaining.length) console.error('Retired constitution/layer still present:', remaining.join(', '))
  if (legacyPresent.length) console.error('Retired landing files still present:', legacyPresent.join(', '))
  process.exit(1)
}
console.log('Avenize constitution replacement closeout static gate: PASS')
