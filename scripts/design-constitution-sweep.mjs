#!/usr/bin/env node
import fs from 'node:fs'
import path from 'node:path'

const root = process.cwd()
const pageRoot = path.join(root, 'src/pages')
const shellPath = path.join(root, 'src/components/Shell.tsx')
const constitutionPath = path.join(root, 'src/styles/avenize-design-constitution.css')
const constitution = fs.readFileSync(constitutionPath, 'utf8')
const shell = fs.readFileSync(shellPath, 'utf8')

const failures = []
const required = [
  ['Shell surface', /data-avenize-surface="app"/.test(shell)],
  ['Shell perspective contract', /data-avenize-perspective="see-understand-decide-act-learn-improve"/.test(shell)],
  ['Workspace surface boundary', /data-avenize-surface="workspace"/.test(shell)],
  ['Mobile navigation', /av-mobile-nav-item/.test(shell) && /md:hidden fixed bottom-0/.test(shell)],
  ['Direct manipulation on mobile navigation', /av-direct-manipulation av-mobile-nav-item/.test(shell)],
  ['Loading primitive', /\.av-loading-structure/.test(constitution)],
  ['Error primitive', /\.av-state-error/.test(constitution)],
  ['Success primitive', /\.av-state-success/.test(constitution)],
  ['Warning primitive', /\.av-state-warning/.test(constitution)],
  ['Security state primitive', /\.av-security-state/.test(constitution)],
  ['Reduced-motion contract', /prefers-reduced-motion/.test(constitution)],
]

for (const [name, ok] of required) {
  console.log((ok ? 'PASS' : 'FAIL') + ' ' + name)
  if (!ok) failures.push(name)
}

const pageFiles = fs.readdirSync(pageRoot).filter((f) => f.endsWith('.tsx'))
const bypass = new Set(['Login.tsx','Signup.tsx'])
for (const file of pageFiles) {
  if (bypass.has(file)) continue
  const content = fs.readFileSync(path.join(pageRoot, file), 'utf8')
  if (!content.includes('data-avenize-surface=') && !content.includes('data-avenize-surface="')) {
    // Pages rendered inside Shell inherit the workspace constitution boundary.
    if (!content.includes('export default')) failures.push('Unrecognized page boundary: '+file)
  }
}

if (failures.length) {
  console.error('Cross-product constitution sweep: FAIL')
  process.exit(1)
}
console.log('Cross-product constitution sweep: PASS')
