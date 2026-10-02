#!/usr/bin/env node
import fs from 'node:fs'
import path from 'node:path'

const root = process.cwd()
const required = [
  ['Avenize design constitution', 'AVENIZE-DESIGN-CONSTITUTION.md'],
  ['Avenize brand constitution', 'AVENIZE-BRAND-CONSTITUTION.md'],
  ['Implementation design rules', 'DESIGN.md'],
  ['Design intelligence skill', '.agents/skills/avenize-design-intelligence/SKILL.md'],
  ['Design reference registry', 'docs/design/AVENIZE_DESIGN_REFERENCE_REGISTRY.md'],
  ['Design sweep', 'scripts/design-constitution-sweep.mjs'],
]

const failures = []
for (const [name, rel] of required) {
  const ok = fs.existsSync(path.join(root, rel))
  console.log((ok ? 'PASS' : 'FAIL') + ' ' + name)
  if (!ok) failures.push(name)
}

const constitution = fs.readFileSync(path.join(root, 'DESIGN.md'), 'utf8')
const skill = fs.readFileSync(path.join(root, '.agents/skills/avenize-design-intelligence/SKILL.md'), 'utf8')
const registry = fs.readFileSync(path.join(root, 'docs/design/AVENIZE_DESIGN_REFERENCE_REGISTRY.md'), 'utf8')

for (const [name, haystack, needle] of [
  ['External references remain subordinate', constitution, 'External references are inputs, not authorities.'],
  ['Reference extraction rule', skill, 'Extract principles, not screenshots'],
  ['Avenize normalization rule', registry, 'Reference → principle → Avenize pattern'],
  ['Browser verification rule', skill, 'Browser verification'],
  ['Legacy UI anti-regression rule', registry, 'legacy visual language'],
]) {
  const ok = haystack.includes(needle)
  console.log((ok ? 'PASS' : 'FAIL') + ' ' + name)
  if (!ok) failures.push(name)
}

if (failures.length) {
  console.error('Avenize design intelligence gate: FAIL')
  process.exit(1)
}
console.log('Avenize design intelligence gate: PASS')
