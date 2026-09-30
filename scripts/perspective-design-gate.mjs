import fs from 'node:fs'
import path from 'node:path'

const root = process.cwd()
const read = (p) => fs.readFileSync(path.join(root, p), 'utf8')
const checks = [
  ['perspective matrix', 'docs/constitution/AVENIZE_PRODUCT_PERSPECTIVES.md', ['Alex Hormozi', 'Steve Jobs', 'Elon Musk', 'Donald Trump', 'Jeff Bezos', 'Dieter Rams', 'Walt Disney', 'Reed Hastings', 'Satya Nadella', 'Peter Drucker', 'W. Edwards Deming', 'Don Norman', 'Clayton Christensen', 'Sheryl Sandberg', 'Paul Graham', 'Jony Ive']],
  ['shared perspective runtime', 'src/components/ui/avenize-perspective-surface.tsx', ['AvenizePerspectiveSurface', 'data-avenize-module', 'data-avenize-density']],
  ['visual semantics', 'src/styles/avenize-visual-system.css', ['data-avenize-object', 'data-avenize-action', 'data-avenize-state', 'prefers-reduced-motion', '--av-module-crm', '--av-module-finance']],
  ['navigation taxonomy', 'src/components/Shell.tsx', ['MODULE_BY_TOOL_KEY', 'moduleForToolKey', 'data-avenize-module']],
  ['business brief hierarchy', 'src/components/BusinessBrief.tsx', ['data-avenize-object="identity"', 'data-avenize-object="context"', 'data-avenize-action="primary"']],
  ['dashboard surface', 'src/pages/Dashboard.tsx', ['<AvenizePerspectiveSurface module="dashboard"']],
  ['crm surface', 'src/pages/CRM.tsx', ['<AvenizePerspectiveSurface module="crm"']],
  ['finance surface', 'src/pages/FinanceCenter.tsx', ['<AvenizePerspectiveSurface module="finance"']],
  ['projects surface', 'src/pages/ProjectsNigeria.tsx', ['<AvenizePerspectiveSurface module="projects"']],
  ['people surface', 'src/pages/People.tsx', ['<AvenizePerspectiveSurface module="hr"']],
  ['Sarah surface', 'src/pages/AskAvenize.tsx', ['<AvenizePerspectiveSurface module="intelligence"']],
]
let failed = 0
for (const [name, file, needles] of checks) {
  const content = read(file)
  const missing = needles.filter((needle) => !content.includes(needle))
  if (missing.length) { failed++; console.error('FAIL ' + name + ': ' + missing.join(', ')) }
  else console.log('PASS ' + name)
}
if (failed) process.exit(1)
console.log('PERSPECTIVE_DESIGN_GATE PASS (' + checks.length + '/' + checks.length + ')')
