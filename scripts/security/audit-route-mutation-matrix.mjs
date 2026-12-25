#!/usr/bin/env node
//
// Route-to-component mutation matrix.
// Direct component-source discovery only; imported child components and server
// handlers still require separate tracing. This is not a vulnerability verdict.
//
import { existsSync, readFileSync, writeFileSync } from 'node:fs'
import { parseSync } from 'oxc-parser'

const appFile = 'src/App.tsx'
const appSource = readFileSync(appFile, 'utf8')
const appAst = parseSync(appFile, appSource)
if (appAst.errors?.length) {
  console.error(`Cannot parse ${appFile}: ${appAst.errors[0].message}`)
  process.exit(1)
}

function resolveModule(modulePath) {
  const base = modulePath.startsWith('./') ? `src/${modulePath.slice(2)}` : modulePath
  const candidates = /\.[cm]?[jt]sx?$/.test(base)
    ? [base]
    : [`${base}.tsx`, `${base}.ts`, `${base}.jsx`, `${base}.js`, `${base}/index.tsx`]
  return candidates.find((candidate) => existsSync(candidate)) ?? null
}

const componentFiles = new Map()
for (const match of appSource.matchAll(/const\s+([A-Z][A-Za-z0-9_]*)\s*=\s*lazy\(\(\)\s*=>\s*import\(['"]([^'"]+)['"]\)/g)) {
  const file = resolveModule(match[2])
  if (file) componentFiles.set(match[1], file)
}

const parents = new Map()
const routes = []
function walk(node, parent = null) {
  if (!node || typeof node !== 'object') return
  if (Array.isArray(node)) {
    for (const child of node) walk(child, parent)
    return
  }
  if (parent) parents.set(node, parent)
  if (node.type === 'JSXElement' && node.openingElement?.name?.name === 'Route') routes.push(node)
  for (const [key, value] of Object.entries(node)) {
    if (key === 'parent' || key === 'type' || key === 'start' || key === 'end') continue
    if (Array.isArray(value)) walk(value, node)
    else if (value && typeof value === 'object' && typeof value.type === 'string') walk(value, node)
  }
}
walk(appAst.program)

const attr = (route, name) => route.openingElement.attributes.find((a) => a.type === 'JSXAttribute' && a.name?.name === name)
function stringValue(attribute) {
  if (!attribute?.value) return null
  if (['Literal', 'StringLiteral'].includes(attribute.value.type) && typeof attribute.value.value === 'string') return attribute.value.value
  if (attribute.value.type === 'JSXExpressionContainer') {
    const expression = attribute.value.expression
    if (['Literal', 'StringLiteral'].includes(expression?.type) && typeof expression.value === 'string') return expression.value
  }
  return null
}
function expressionText(attribute) {
  return attribute?.value ? appSource.slice(attribute.value.start, attribute.value.end) : ''
}
function routeComponent(elementText) {
  for (const match of elementText.matchAll(/<([A-Z][A-Za-z0-9_]*)\b/g)) {
    const file = componentFiles.get(match[1])
    if (file) return { component: match[1], file }
  }
  return { component: null, file: null }
}
function memberName(node) {
  if (node?.type !== 'MemberExpression') return null
  if (!node.computed && node.property?.type === 'Identifier') return node.property.name
  if (node.computed && ['Literal', 'StringLiteral'].includes(node.property?.type)) return node.property.value
  return null
}
function unwrap(node) {
  let current = node
  while (current && ['ChainExpression', 'TSAsExpression', 'TSNonNullExpression', 'ParenthesizedExpression', 'TSInstantiationExpression'].includes(current.type)) current = current.expression
  return current
}
function findFromCall(node) {
  let current = unwrap(node)
  while (current) {
    if (current.type === 'CallExpression' && memberName(current.callee) === 'from') return current
    if (current.type === 'CallExpression' && current.callee?.type === 'MemberExpression') current = unwrap(current.callee.object)
    else if (current.type === 'MemberExpression') current = unwrap(current.object)
    else break
  }
  return null
}
function literalName(node) {
  const value = unwrap(node)
  if (['Literal', 'StringLiteral'].includes(value?.type) && typeof value.value === 'string') return value.value
  if (value?.type === 'TemplateLiteral' && value.expressions?.length === 0) return value.quasis?.[0]?.value?.cooked ?? null
  return null
}
function collectCalls(node, visit) {
  if (!node || typeof node !== 'object') return
  if (Array.isArray(node)) {
    for (const child of node) collectCalls(child, visit)
    return
  }
  if (node.type === 'CallExpression') visit(node)
  for (const [key, value] of Object.entries(node)) {
    if (key === 'type' || key === 'start' || key === 'end') continue
    if (Array.isArray(value)) collectCalls(value, visit)
    else if (value && typeof value === 'object' && typeof value.type === 'string') collectCalls(value, visit)
  }
}
const surfaceCache = new Map()
function mutationSurface(file) {
  if (!file) return { tableMutations: [], storageMutations: [], rpcCalls: [], edgeInvocations: [], parseError: null }
  if (surfaceCache.has(file)) return surfaceCache.get(file)
  const source = readFileSync(file, 'utf8')
  const parsed = parseSync(file, source)
  if (parsed.errors?.length) {
    const result = { tableMutations: [], storageMutations: [], rpcCalls: [], edgeInvocations: [], parseError: parsed.errors[0].message }
    surfaceCache.set(file, result)
    return result
  }
  const result = { tableMutations: [], storageMutations: [], rpcCalls: [], edgeInvocations: [], parseError: null }
  collectCalls(parsed.program, (call) => {
    const method = memberName(call.callee)
    const line = source.slice(0, call.start).split('\n').length
    if (['insert', 'update', 'upsert', 'delete'].includes(method)) {
      const fromCall = findFromCall(call.callee?.object)
      if (!fromCall) return
      const table = literalName(fromCall.arguments?.[0]) ?? '<dynamic>'
      const target = memberName(fromCall.callee?.object) === 'storage' ? result.storageMutations : result.tableMutations
      target.push({ line, table, action: method })
      return
    }
    if (method === 'rpc') {
      result.rpcCalls.push({ line, name: literalName(call.arguments?.[0]) ?? '<dynamic>' })
      return
    }
    if (method === 'invoke' && memberName(call.callee?.object) === 'functions') {
      result.edgeInvocations.push({ line, name: literalName(call.arguments?.[0]) ?? '<dynamic>' })
    }
  })
  surfaceCache.set(file, result)
  return result
}

const inventory = routes.map((route) => {
  const pathAttribute = attr(route, 'path')
  const path = stringValue(pathAttribute)
  const pathExpression = path === null && pathAttribute ? expressionText(pathAttribute) : null
  const elementText = expressionText(attr(route, 'element'))
  const { component, file } = routeComponent(elementText)
  const surface = mutationSurface(file)
  const ancestors = []
  let current = route
  while ((current = parents.get(current))) {
    if (current.type === 'JSXElement' && current.openingElement?.name?.name === 'Route') {
      const ancestorPath = stringValue(attr(current, 'path'))
      ancestors.push(ancestorPath ?? '[dynamic/pathless]')
    }
  }
  return {
    path: path ?? (pathExpression ? `[dynamic ${pathExpression}]` : '[index or pathless]'),
    line: appSource.slice(0, route.start).split('\n').length,
    component,
    sourceFile: file,
    ancestorPaths: ancestors.reverse(),
    directComponentSurface: {
      tableMutations: surface.tableMutations,
      storageMutations: surface.storageMutations,
      rpcCalls: surface.rpcCalls,
      edgeInvocations: surface.edgeInvocations,
      parseError: surface.parseError,
    },
    reviewStatus: 'REVIEW_REQUIRED',
  }
}).sort((a, b) => a.line - b.line)

const summary = inventory.reduce((counts, route) => {
  counts.routes += 1
  if (route.sourceFile) counts.mappedComponentRoutes += 1
  else counts.unmappedComponentRoutes += 1
  if (route.directComponentSurface.tableMutations.length) counts.routesWithTableMutations += 1
  if (route.directComponentSurface.rpcCalls.length) counts.routesWithRpcCalls += 1
  if (route.directComponentSurface.edgeInvocations.length) counts.routesWithEdgeInvocations += 1
  if (route.directComponentSurface.parseError) counts.componentParseErrors += 1
  return counts
}, { routes: 0, mappedComponentRoutes: 0, unmappedComponentRoutes: 0, routesWithTableMutations: 0, routesWithRpcCalls: 0, routesWithEdgeInvocations: 0, componentParseErrors: 0 })

if (!inventory.length || summary.componentParseErrors) {
  console.error(JSON.stringify({ error: 'Route-to-component mutation inventory incomplete', summary }, null, 2))
  process.exit(1)
}
const report = {
  schema_version: 1,
  source: appFile,
  componentResolution: 'Lazy-loaded components imported by App.tsx; direct component file only.',
  scope: 'Direct component source only; imported child components, hooks, server handlers and database policy definitions require separate tracing.',
  summary,
  inventory,
  interpretation: 'Discovery matrix only. Counts identify review targets; they do not establish vulnerabilities or authorization failures.',
}
const serialized = JSON.stringify(report, null, 2)
writeFileSync('route-mutation-matrix.json', serialized)
console.log(serialized)
