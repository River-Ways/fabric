import fs from 'node:fs'

const path = 'src/App.tsx'
let source = fs.readFileSync(path, 'utf8')
const lazyImport = "const OperationalIntelligenceDesks = lazy(() => import('./pages/OperationalIntelligenceDesks'))"
const route = '        <Route path="intelligence/desks" element={mg(\'intelligence\', <OperationalIntelligenceDesks />)} />'

if (!source.includes(lazyImport)) {
  const anchor = "const IntelligenceHub = lazy(() => import('./pages/IntelligenceHub'))"
  if (!source.includes(anchor)) throw new Error(`Could not find import anchor in ${path}`)
  source = source.replace(anchor, `${anchor}\n${lazyImport}`)
}

if (!source.includes(route)) {
  const anchor = '        <Route path="intelligence" element={mg(\'intelligence\', <IntelligenceHub />)} />'
  if (!source.includes(anchor)) throw new Error(`Could not find route anchor in ${path}`)
  source = source.replace(anchor, `${anchor}\n${route}`)
}

fs.writeFileSync(path, source)
console.log(`Operational intelligence desk route wired in ${path}`)
