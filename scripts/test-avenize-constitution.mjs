#!/usr/bin/env node
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import { spawnSync } from 'node:child_process'

const root = fs.mkdtempSync(path.join(os.tmpdir(), 'avenize-constitution-'))
const write = (file, content) => {
  const target = path.join(root, file)
  fs.mkdirSync(path.dirname(target), { recursive: true })
  fs.writeFileSync(target, content)
}
const constitution = '# AVENIZE CONSTITUTION\nThe Home of Human Progress\nsole authority for Avenize brand identity\nWCAG 2.2 AA\nMobile is first-class\nnegative controls\nreal browser\n'
write('AVENIZE_CONSTITUTION.md', constitution)
write('DESIGN.md', 'Subordinate to AVENIZE_CONSTITUTION.md')
write('.agents/skills/avenize-design-intelligence/SKILL.md', 'AVENIZE_CONSTITUTION.md')
write('docs/design/AVENIZE_DESIGN_REFERENCE_REGISTRY.md', 'AVENIZE_CONSTITUTION.md')
write('src/styles/avenize-design-constitution.css', ':root { --av-brand-green: #157342; }')
write('src/styles/avenize-brand.css', ':root { --av-primary:var(--av-brand-green); }')
write('index.html', '<title>Avenize — The Home of Human Progress</title><meta name="theme-color" content="#157342">')
write('.github/workflows/brand-constitution.yml', 'run: npm run avenize:constitution')
write('package.json', JSON.stringify({ scripts: { 'avenize:constitution': 'node scripts/check-avenize-constitution.mjs' } }))
write('scripts/check-avenize-constitution.mjs', '')
write('scripts/test-avenize-constitution.mjs', '')
write('docs/brand/AVENIZE_BRAND_APPROVAL.md', 'Status: APPROVED')
const validator = path.resolve('scripts/check-avenize-constitution.mjs')
const run = () => spawnSync(process.execPath, [validator, root], { encoding: 'utf8' })
let result = run()
if (result.status !== 0) throw new Error('Positive control failed:\n' + result.stdout + result.stderr)
console.log('PASS positive control: compliant fixture passes')
write('docs/brand/AVENIZE_BRAND_APPROVAL.md', 'Status: PENDING')
result = run()
if (result.status === 0) throw new Error('Negative control failed: pending brand approval did not block')
console.log('PASS negative control: pending brand approval blocks')
write('docs/brand/AVENIZE_BRAND_APPROVAL.md', 'Status: APPROVED')
write('AVENIZE-DESIGN-CONSTITUTION.md', 'retired authority')
result = run()
if (result.status === 0) throw new Error('Negative control failed: retired authority did not block')
console.log('PASS negative control: retired constitution blocks')
fs.rmSync(path.join(root, 'AVENIZE-DESIGN-CONSTITUTION.md'))
write('src/styles/avenize-brand.css', ':root { --av-primary: #0B1F44; }')
result = run()
if (result.status === 0) throw new Error('Negative control failed: legacy palette did not block')
console.log('PASS negative control: legacy palette blocks')
fs.rmSync(root, { recursive: true, force: true })
console.log('Avenize constitution negative-control tests: PASS')
