#!/usr/bin/env node
/**
 * Structural route authorization audit.
 *
 * The /app route is the shared trust boundary: every nested route inherits
 * RequireAuth before Shell or any child page can render. Sensitive standalone
 * routes must declare their own RequireAuth wrapper. Legacy owner routes must
 * redirect into the protected app tree.
 */
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
const loadedTypeScript = createRequire(import.meta.url)('typescript')
const ts = loadedTypeScript.default ?? loadedTypeScript

const appPath = 'src/App.tsx'
const testPath = 'tests/ux/auth-matrix.spec.ts'
const appText = readFileSync(appPath, 'utf8')
const testText = readFileSync(testPath, 'utf8')
const source = ts.createSourceFile(appPath, appText, 99, true, 4)

const isRoute = node =>
  (ts.isJsxElement(node) && node.openingElement.tagName.getText(source) === 'Route') ||
  (ts.isJsxSelfClosingElement(node) && node.tagName.getText(source) === 'Route')

const opening = node => ts.isJsxElement(node) ? node.openingElement : node
const attribute = (node, name) => opening(node).attributes.properties.find(
  prop => ts.isJsxAttribute(prop) && prop.name.getText(source) === name,
)
const stringAttribute = (node, name) => {
  const init = attribute(node, name)?.initializer
  return init && ts.isStringLiteral(init) ? init.text : null
}
const expressionText = (node, name) => {
  const init = attribute(node, name)?.initializer
  return init ? init.getText(source) : ''
}
const descendants = node => {
  const found = []
  const visit = current => {
    if (isRoute(current)) found.push(current)
    ts.forEachChild(current, visit)
  }
  if (ts.isJsxElement(node)) for (const child of node.children) visit(child)
  return found
}
const allRoutes = []
const visit = node => {
  if (isRoute(node)) allRoutes.push(node)
  ts.forEachChild(node, visit)
}
visit(source)

const appRoute = allRoutes.find(node => stringAttribute(node, 'path') === '/app' && ts.isJsxElement(node))
if (!appRoute) throw new Error('Missing /app route boundary')
const appElement = expressionText(appRoute, 'element')
if (!appElement.includes('RequireAuth') || !appElement.includes('Shell')) {
  throw new Error('/app must wrap Shell in RequireAuth')
}
const nested = descendants(appRoute)
const nestedPaths = nested.map(node => stringAttribute(node, 'path')).filter(Boolean)
if (nestedPaths.length < 100) throw new Error(`Expected the protected /app tree to contain at least 100 route declarations; found ${nestedPaths.length}`)

const standaloneGuards = {
  '/field-location': 'FieldLocation',
  '/builder': 'BuilderDashboard',
  '/platform-ops': 'PlatformOpsDashboard',
  '/riverways-admin': 'RiverwaysAdmin',
}
for (const [path, page] of Object.entries(standaloneGuards)) {
  const route = allRoutes.find(node => stringAttribute(node, 'path') === path)
  if (!route) throw new Error(`Missing standalone protected route ${path}`)
  const element = expressionText(route, 'element')
  if (!element.includes('RequireAuth') || !element.includes(page)) {
    throw new Error(`${path} must render ${page} behind RequireAuth`)
  }
}
const ownerLegacy = allRoutes.find(node => stringAttribute(node, 'path') === '/owner-insights')
if (!ownerLegacy || !expressionText(ownerLegacy, 'element').includes('/app/owner-intelligence')) {
  throw new Error('/owner-insights must redirect to protected /app/owner-intelligence')
}
const governanceLegacy = allRoutes.find(node => stringAttribute(node, 'path') === '/avenize/governance')
if (!governanceLegacy || !expressionText(governanceLegacy, 'element').includes('/riverways-admin')) {
  throw new Error('/avenize/governance must redirect into the protected Riverways admin surface')
}

for (const path of ['/app/finance', '/field-location', '/builder', '/platform-ops', '/riverways-admin']) {
  if (!testText.includes(path)) throw new Error(`Missing unauthenticated runtime regression coverage for ${path}`)
}

console.log(`PASS: ${nestedPaths.length} nested /app route declarations inherit RequireAuth; ${Object.keys(standaloneGuards).length} privileged standalone routes are explicitly guarded; legacy owner/governance paths redirect into protected surfaces; unauthenticated runtime regressions are present.`)
