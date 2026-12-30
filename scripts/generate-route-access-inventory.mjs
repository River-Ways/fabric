#!/usr/bin/env node
/**
 * AST-backed inventory of the React Router tree in src/App.tsx.
 *
 * This is an INTERNAL application route/access map, not sitemap.xml.
 * guarded() is recorded as an error boundary only; it is never interpreted
 * as authentication. Child routes inherit the /app RequireAuth parent.
 */
import { createHash } from 'node:crypto'
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { dirname, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import ts from '@typescript/typescript6'

const SOURCE_PATH = 'src/App.tsx'
const OUTPUT_PATH = 'docs/operations/generated/application-route-inventory.json'
const EXPECTED = {
  staticRouteDefinitions: 183,
  generatedLegacyAliases: 28,
  totalRouteDefinitions: 211,
}
const PLATFORM_ADMIN_COMPONENTS = new Set([
  'BuilderDashboard',
  'PlatformOpsDashboard',
  'RiverwaysAdmin',
])
const JSX_WRAPPERS = new Set([
  'RequireAuth',
  'OnboardingGate',
  'Navigate',
])

function getJsxTag(node, sourceFile) {
  return node.tagName.getText(sourceFile)
}

function getAttribute(opening, name) {
  return opening.attributes.properties.find(
    (property) => ts.isJsxAttribute(property) && property.name.getText() === name,
  ) ?? null
}

function getAttributeExpression(attribute) {
  if (!attribute?.initializer) return null
  if (ts.isStringLiteral(attribute.initializer) || ts.isNoSubstitutionTemplateLiteral(attribute.initializer)) {
    return attribute.initializer
  }
  if (ts.isJsxExpression(attribute.initializer)) return attribute.initializer.expression ?? null
  return null
}

function templateValue(expression, sourceFile) {
  if (!expression) return null
  if (ts.isStringLiteral(expression) || ts.isNoSubstitutionTemplateLiteral(expression)) return expression.text
  if (ts.isTemplateExpression(expression)) {
    let value = expression.head.text
    for (const span of expression.templateSpans) {
      value += `\${${span.expression.getText(sourceFile)}}${span.literal.text}`
    }
    return value
  }
  return expression.getText(sourceFile)
}

function findAppRoutes(sourceFile) {
  let values = []
  function visit(node) {
    if (
      ts.isVariableDeclaration(node) &&
      ts.isIdentifier(node.name) &&
      node.name.text === 'appRoutes' &&
      node.initializer &&
      ts.isArrayLiteralExpression(node.initializer)
    ) {
      values = node.initializer.elements
        .filter((element) => ts.isStringLiteral(element))
        .map((element) => element.text)
      return
    }
    ts.forEachChild(node, visit)
  }
  visit(sourceFile)
  return values
}

function firstPageComponent(expression, sourceFile) {
  if (!expression) return null
  let found = null
  function visit(node) {
    if (found) return
    if (ts.isJsxSelfClosingElement(node) || ts.isJsxOpeningElement(node)) {
      const tag = getJsxTag(node, sourceFile)
      if (/^[A-Z]/.test(tag) && !JSX_WRAPPERS.has(tag)) {
        found = tag
        return
      }
    }
    ts.forEachChild(node, visit)
  }
  visit(expression)
  return found
}

function findNavigateTarget(expression, sourceFile) {
  if (!expression) return null
  let target = null
  function visit(node) {
    if (target !== null) return
    if (ts.isJsxSelfClosingElement(node) || ts.isJsxOpeningElement(node)) {
      if (getJsxTag(node, sourceFile) === 'Navigate') {
        target = templateValue(getAttributeExpression(getAttribute(node, 'to')), sourceFile)
        return
      }
    }
    ts.forEachChild(node, visit)
  }
  visit(expression)
  return target
}

function combinePath(parentPath, childPath) {
  if (childPath === null || childPath === undefined || childPath === '') return parentPath ?? '/'
  if (childPath.startsWith('/')) return childPath.replace(/\/{2,}/g, '/')
  if (childPath === '*') return parentPath ? `${parentPath.replace(/\/$/, '')}/*` : '*'
  const parent = parentPath && parentPath !== '/' ? parentPath.replace(/\/$/, '') : ''
  return `${parent}/${childPath}`.replace(/\/{2,}/g, '/')
}

function routeWrapper(expressionText, redirectTo) {
  if (redirectTo !== null) return 'redirect'
  if (/\bmg\s*\(/.test(expressionText)) return 'module-gated'
  if (/<RequireAuth\b/.test(expressionText)) return 'authenticated'
  if (/\bguarded\s*\(/.test(expressionText)) return 'error-boundary-only'
  return 'unclassified'
}

function moduleKeyFrom(expressionText) {
  return expressionText.match(/\bmg\s*\(\s*['"]([^'"]+)['"]/)?.[1] ?? null
}

function routeExpression(opening, sourceFile) {
  const attribute = getAttribute(opening, 'element')
  const expression = getAttributeExpression(attribute)
  return {
    expression,
    text: expression ? expression.getText(sourceFile) : '',
  }
}

export function buildInventory(source) {
  const sourceFile = ts.createSourceFile(
    SOURCE_PATH,
    source,
    ts.ScriptTarget.Latest,
    true,
    ts.ScriptKind.TSX,
  )
  const appRoutes = findAppRoutes(sourceFile)
  const routes = []

  function addRoute(opening, parentRoute) {
    const pathAttribute = getAttribute(opening, 'path')
    const pathExpression = getAttributeExpression(pathAttribute)
    const index = getAttribute(opening, 'index') !== null
    const sourceLine = sourceFile.getLineAndCharacterOfPosition(opening.getStart(sourceFile)).line + 1
    const parentPath = parentRoute?.pathPattern ?? null

    // Expand the one data-driven legacy alias map into concrete, auditable rows.
    if (pathExpression && ts.isIdentifier(pathExpression) && pathExpression.text === 'route') {
      const element = routeExpression(opening, sourceFile)
      const redirectTo = findNavigateTarget(element.expression, sourceFile)
      for (const slug of appRoutes) {
        routes.push({
          pathPattern: combinePath(null, slug),
          component: null,
          wrapper: 'redirect',
          moduleKey: null,
          redirectTo: redirectTo?.replaceAll('${route}', slug) ?? `/app/${slug}`,
          requiresAuthentication: Boolean(parentRoute?.requiresAuthentication),
          inheritsAuthenticationFrom: parentPath,
          index: false,
          generated: true,
          sourceLine,
          specialBoundary: 'Legacy alias; destination route owns its own access checks.',
        })
      }
      return parentRoute
    }

    let rawPath = null
    if (pathExpression && (ts.isStringLiteral(pathExpression) || ts.isNoSubstitutionTemplateLiteral(pathExpression))) {
      rawPath = pathExpression.text
    } else if (pathExpression && ts.isIdentifier(pathExpression)) {
      rawPath = `<dynamic:${pathExpression.text}>`
    }
    if (index) rawPath = ''

    const pathPattern = combinePath(parentPath, rawPath)
    const element = routeExpression(opening, sourceFile)
    const redirectTo = findNavigateTarget(element.expression, sourceFile)
    const wrapper = routeWrapper(element.text, redirectTo)
    const component = firstPageComponent(element.expression, sourceFile)
    const moduleKey = moduleKeyFrom(element.text)
    const explicitAuth = /<RequireAuth\b/.test(element.text)
    const requiresAuthentication = Boolean(parentRoute?.requiresAuthentication || explicitAuth || wrapper === 'module-gated')

    let specialBoundary = 'Route wrapper does not prove component or data authorization; inspect component and server boundary.'
    if (component && PLATFORM_ADMIN_COMPONENTS.has(component)) {
      specialBoundary = 'River Ways platform-admin allowlist must be enforced server-side; customer business roles must never grant this access.'
    } else if (pathPattern.includes(':token')) {
      specialBoundary = 'Token-scoped authorization required; test valid, expired, revoked and cross-tenant tokens.'
    } else if (moduleKey) {
      specialBoundary = `Verify can_access_module('${moduleKey}') against canonical entitlement, readiness and tenant membership.`
    } else if (pathPattern === '/app') {
      specialBoundary = 'Parent authentication boundary for every nested /app route.'
    } else if (parentRoute?.pathPattern === '/app') {
      specialBoundary = 'Inherits /app authentication; verify component-level role, tenant and server-side data authorization.'
    }

    const route = {
      pathPattern,
      component,
      wrapper,
      moduleKey,
      redirectTo,
      requiresAuthentication,
      inheritsAuthenticationFrom: parentPath,
      index,
      generated: false,
      sourceLine,
      specialBoundary,
    }
    routes.push(route)
    return route
  }

  function visit(node, parentRoute = null) {
    if (ts.isJsxElement(node) && getJsxTag(node.openingElement, sourceFile) === 'Route') {
      const route = addRoute(node.openingElement, parentRoute)
      for (const child of node.children) visit(child, route)
      return
    }
    if (ts.isJsxSelfClosingElement(node) && getJsxTag(node, sourceFile) === 'Route') {
      addRoute(node, parentRoute)
      return
    }
    ts.forEachChild(node, (child) => visit(child, parentRoute))
  }
  visit(sourceFile)

  const staticRoutes = routes.filter((route) => !route.generated)
  const generatedRoutes = routes.filter((route) => route.generated)
  const nonIndexRoutes = routes.filter((route) => !route.index)
  const groups = new Map()
  for (const route of nonIndexRoutes) {
    const group = groups.get(route.pathPattern) ?? []
    group.push(route)
    groups.set(route.pathPattern, group)
  }
  const duplicatePaths = [...groups.entries()]
    .filter(([, group]) => group.length > 1)
    .map(([pathPattern, group]) => ({
      pathPattern,
      definitions: group.map(({ component, wrapper, redirectTo, sourceLine, generated }) => ({
        component, wrapper, redirectTo, sourceLine, generated,
      })),
    }))
  const routeConflicts = duplicatePaths.filter(({ definitions }) => {
    const signatures = new Set(definitions.map((route) =>
      JSON.stringify([route.component, route.wrapper, route.redirectTo]),
    ))
    return signatures.size > 1
  })

  return {
    schemaVersion: 1,
    source: SOURCE_PATH,
    sourceSha256: createHash('sha256').update(source).digest('hex'),
    summary: {
      staticRouteDefinitions: staticRoutes.length,
      rootLevelStaticRoutes: staticRoutes.filter((route) => !route.inheritsAuthenticationFrom).length,
      nestedRoutes: staticRoutes.filter((route) => route.inheritsAuthenticationFrom === '/app' && !route.index).length,
      indexRoutes: staticRoutes.filter((route) => route.index).length,
      generatedLegacyAliases: generatedRoutes.length,
      totalRouteDefinitions: routes.length,
      uniqueNonIndexPathPatterns: new Set(nonIndexRoutes.map((route) => route.pathPattern)).size,
      duplicatePathGroups: duplicatePaths.length,
      conflictingPathGroups: routeConflicts.length,
    },
    routes: routes.sort((a, b) => a.sourceLine - b.sourceLine || a.pathPattern.localeCompare(b.pathPattern)),
    duplicatePaths,
    routeConflicts,
  }
}

function checkInventory(inventory) {
  const failures = []
  for (const [key, expected] of Object.entries(EXPECTED)) {
    if (inventory.summary[key] !== expected) {
      failures.push(`${key}: expected ${expected}, found ${inventory.summary[key]}`)
    }
  }
  if (inventory.duplicatePaths.length) {
    failures.push(`duplicate route patterns: ${inventory.duplicatePaths.map((item) => item.pathPattern).join(', ')}`)
  }
  const byPath = (path) => inventory.routes.filter((route) => route.pathPattern === path && !route.index)
  const knowledge = byPath('/knowledge')
  if (knowledge.length !== 1 || knowledge[0].component !== 'HelpCenter') {
    failures.push('/knowledge must resolve only to the public HelpCenter route; it must not be shadowed by a legacy app alias')
  }
  const dashboard = byPath('/dashboard')
  if (dashboard.length !== 1 || dashboard[0].redirectTo !== '/app') {
    failures.push('/dashboard must redirect directly to /app without a second redirect hop')
  }
  const appRoutes = inventory.routes.filter((route) =>
    route.pathPattern === '/app' || route.pathPattern.startsWith('/app/'),
  )
  if (appRoutes.some((route) => !route.requiresAuthentication)) {
    failures.push('every /app route must inherit or declare authentication')
  }
  const platformRoutes = inventory.routes.filter((route) =>
    route.component && PLATFORM_ADMIN_COMPONENTS.has(route.component),
  )
  if (platformRoutes.length !== 3 || platformRoutes.some((route) => !route.requiresAuthentication)) {
    failures.push('all three River Ways platform-admin routes must declare an authenticated entry boundary')
  }
  return failures
}

function main() {
  const source = readFileSync(resolve(SOURCE_PATH), 'utf8')
  const inventory = buildInventory(source)
  const failures = checkInventory(inventory)
  if (process.argv.includes('--check')) {
    if (failures.length) {
      console.error('[route-inventory] FAIL')
      for (const failure of failures) console.error(` - ${failure}`)
      process.exitCode = 1
      return
    }
    console.log(
      `[route-inventory] PASS: ${inventory.summary.staticRouteDefinitions} static + ${inventory.summary.generatedLegacyAliases} generated = ${inventory.summary.totalRouteDefinitions} route definitions; ${inventory.summary.uniqueNonIndexPathPatterns} unique paths; no conflicting duplicate paths.`,
    )
    return
  }
  if (failures.length) {
    console.error('[route-inventory] Refusing to write an inventory with structural failures:')
    for (const failure of failures) console.error(` - ${failure}`)
    process.exitCode = 1
    return
  }
  const output = resolve(OUTPUT_PATH)
  mkdirSync(dirname(output), { recursive: true })
  writeFileSync(output, `${JSON.stringify(inventory, null, 2)}\n`)
  console.log(`[route-inventory] Wrote ${output}`)
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main()
}
