#!/usr/bin/env node
import fs from 'node:fs'
import path from 'node:path'

const root = path.resolve(process.argv[2] || process.cwd())
const failures = []
const read = (file) => fs.readFileSync(path.join(root, file), 'utf8')
const exists = (file) => fs.existsSync(path.join(root, file))
const check = (name, ok, detail = '') => {
  console.log(`${ok ? 'PASS' : 'FAIL'} ${name}${detail ? ': ' + detail : ''}`)
  if (!ok) failures.push(name)
}

const requiredFiles = [
  'AVENIZE_CONSTITUTION.md',
  'DESIGN.md',
  'src/styles/avenize-design-constitution.css',
  'src/styles/avenize-brand.css',
  'scripts/check-avenize-constitution.mjs',
  'scripts/test-avenize-constitution.mjs',
  '.agents/skills/avenize-design-intelligence/SKILL.md',
  'docs/design/AVENIZE_DESIGN_REFERENCE_REGISTRY.md',
  'index.html',
  'package.json',
  'docs/brand/AVENIZE_BRAND_APPROVAL.md',
  '.github/workflows/brand-constitution.yml',
]
for (const file of requiredFiles) check(`required file ${file}`, exists(file))

const retired = [
  'AVENIZE-DESIGN-CONSTITUTION.md',
  'AVENIZE-BRAND-CONSTITUTION.md',
  'docs/constitution/AVENIZE_DESIGN_CONSTITUTION.md',
]
for (const file of retired) check(`retired authority removed ${file}`, !exists(file))

if (requiredFiles.every(exists)) {
  const constitution = read('AVENIZE_CONSTITUTION.md')
  const design = read('DESIGN.md')
  const skill = read('.agents/skills/avenize-design-intelligence/SKILL.md')
  const registry = read('docs/design/AVENIZE_DESIGN_REFERENCE_REGISTRY.md')
  const tokens = read('src/styles/avenize-design-constitution.css')
  const brand = read('src/styles/avenize-brand.css')
  const html = read('index.html')
  const workflow = read('.github/workflows/brand-constitution.yml')
  const brandApproval = read('docs/brand/AVENIZE_BRAND_APPROVAL.md')
  const pkg = JSON.parse(read('package.json'))
  check('constitution identifies the new brand idea', constitution.includes('The Home of Human Progress'))
  check('constitution defines one identity authority', constitution.includes('sole authority for Avenize brand identity'))
  check('constitution establishes mobile and accessibility law', constitution.includes('WCAG 2.2 AA') && constitution.includes('Mobile is first-class'))
  check('constitution defines executable completion', constitution.includes('negative controls') && constitution.includes('real browser'))
  check('implementation guidance subordinates to new authority', design.includes('AVENIZE_CONSTITUTION.md') && !/AVENIZE-(DESIGN|BRAND)-CONSTITUTION\.md/.test(design))
  check('agent skill uses new authority', skill.includes('AVENIZE_CONSTITUTION.md') && !/AVENIZE-(DESIGN|BRAND)-CONSTITUTION\.md/.test(skill))
  check('reference registry uses new authority', registry.includes('AVENIZE_CONSTITUTION.md') && !/AVENIZE-(DESIGN|BRAND)-CONSTITUTION\.md/.test(registry))
  check('green brand token exists', /--av-brand-green\s*:\s*#[\da-f]{6}/i.test(tokens))
  check('primary brand token consumes green token', /--av-primary\s*:\s*var\(--av-brand-green\)/.test(brand))
  const forbiddenTokens = /--av-brand-navy|--av-brand-gold|--av-mark-blue|--av-mark-cyan|#0B1F44|#D4AF37/i
  check('legacy navy/gold identity tokens are absent', !forbiddenTokens.test(tokens + '\n' + brand))
  check('canonical mark colour resolves to provisional brand green', /--av-mark-green\s*:\s*var\(--av-brand-green\)/.test(tokens))
  check('primary hover states use the green brand family', /--av-primary-hover\s*:\s*#[\da-f]{6}/i.test(brand) && !/--av-primary-soft-hover\s*:\s*rgba\(11,31,68/i.test(brand))
  check('canonical green declaration has a real line break', !tokens.includes(String.raw`\n  --av-brand-green`))
  check('brand palette approval recorded', /^Status:\s*APPROVED\s*$/m.test(brandApproval))
  check('public metadata names the new brand idea', html.includes('The Home of Human Progress') && html.includes('theme-color') && html.includes('#157342'))
  check('npm exposes the constitution gate', pkg.scripts?.['avenize:constitution'] === 'node scripts/check-avenize-constitution.mjs')
  check('CI invokes the same constitution gate', workflow.includes('npm run avenize:constitution'))
}

if (failures.length) {
  console.error(`Avenize constitution enforcement: FAIL (${failures.length})`)
  process.exit(1)
}
console.log('Avenize constitution enforcement: PASS')
