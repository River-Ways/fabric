import { readFile } from 'node:fs/promises'
import { resolve } from 'node:path'

const shellPath = resolve(process.cwd(), 'src/components/Shell.tsx')
const shell = await readFile(shellPath, 'utf8')

const requiredContracts = [
  ['desktop taskbar is fixed', /fixed inset-y-0 z-30/],
  ['taskbar can move right', /sidebarPosition === 'right' \? 'right-0 border-l border-r-0' : 'left-0 border-r border-l-0'/],
  ['taskbar mover control exists', /Move taskbar to right.*Move taskbar to left/s],
  ['taskbar position persists', /avenize-sidebar-position/],
  ['desktop header reflows around taskbar', /sidebarPosition === 'right' \? 'left-0 right-60' : 'left-60 right-0'/],
  ['desktop content reflows around taskbar', /sidebarPosition === 'right' \? 'md:ml-0 md:mr-60' : 'md:ml-60 md:mr-0'/],
  ['mobile navigation remains present', /MOBILE_NAV_ITEMS/],
]

const failures = requiredContracts
  .filter(([, pattern]) => !pattern.test(shell))
  .map(([name]) => name)

if (failures.length) {
  console.error('Avenize UI contract FAILED.')
  console.error('The Saturday-approved persistent taskbar interface is a protected product standard.')
  console.error('Missing contracts:')
  for (const failure of failures) console.error(` - ${failure}`)
  process.exit(1)
}

console.log(`Avenize UI contract PASS: ${requiredContracts.length}/${requiredContracts.length} persistent-taskbar contracts present.`)
