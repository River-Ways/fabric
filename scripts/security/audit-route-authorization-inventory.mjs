#!/usr/bin/env node
//
// Route authorization inventory for the React Router application.
// This is a discovery/control-mapping artifact, NOT proof that the backing
// RPC, Edge Function, storage bucket, or data operation authorizes correctly.
// Every route remains REVIEW_REQUIRED until paired with negative tests.
//
import { readFileSync } from 'node:fs'
import { parseSync } from 'oxc-parser'

const file = 'src/App.tsx'
const source = readFileSync(file, 'utf8')
const parsed = parseSync(file, source, { sourceType: 'module' })
if (parsed.errors?.length) {
  console.error(`Cannot parse ${file}: ${parsed.errors[0].message}`)
  process.exit(1)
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
  if (node.type === 'JSXElement' && node.openingElement?.name?.name === 'Route') {
    routes.push(node)
  }
  for (const [key, value] of Object.entries(node)) {
    if (key === 'parent' || key === 'type' || key === 'start' || key === 'end') continue
    if (Array.isArray(value)) walk(value, node)
    else if (value && typeof value === 'object' && typeof value.type === 'string') walk(value, node)
  }
}
walk(parsed.program)

function attributes(element) {
  return element.openingElement.attributes.filter((a) => a.type === 'JSXAttribute')
}
function attribute(element, name) {
  return attributes(element).find((a) => a.name?.name === name)
}
function stringValue(attr) {
  if (!attr?.value) return null
  if (attr.value.type === 'Literal' && typeof attr.value.value === 'string') return attr.value.value
  if (attr.value.type === 'StringLiteral' && typeof attr.value.value === 'string') return attr.value.value
  if (attr.value.type === 'JSXExpressionContainer') {
    const expression = attr.value.expression
    if (expression?.type === 'Literal' && typeof expression.value === 'string') return expression.value
    if (expression?.type === 'StringLiteral' && typeof expression.value === 'string') return expression.value
  }
  return null
}
function expressionText(attr) {
  if (!attr?.value) return ''
  return source.slice(attr.value.start, attr.value.end)
}
function ancestorRoutes(node) {
  const found = []
  let current = node
  while ((current = parents.get(current))) {
    if (current.type === 'JSXElement' && current.openingElement?.name?.name === 'Route') found.push(current)
  }
  return found
}
function lineOf(node) {
  return source.slice(0, node.start).split('\n').length
}
function pageSource(elementText) {
  const component = elementText.match(/<([A-Z][A-Za-z0-9_]*)\s*\/?\s*>/)?.[1]
  if (!component) return ''
  try {
    return readFileSync(`src/pages/${component}.tsx`, 'utf8')
  } catch {
    return ''
  }
}
function classify(path, elementText, ancestors, componentText) {
  const inheritedAppGuard = ancestors.some((route) => stringValue(attribute(route, 'path')) === '/app')
  if (inheritedAppGuard) return { boundary: 'inherited_require_auth', evidence: 'Nested beneath /app route whose element wraps Shell in RequireAuth.' }
  if (/RequireAuth/.test(elementText)) return { boundary: 'explicit_require_auth', evidence: 'Route element explicitly contains RequireAuth.' }
  if (/OnboardingGate/.test(elementText)) return { boundary: 'onboarding_gate', evidence: 'Route element is wrapped by OnboardingGate; verify its session and membership contract.' }
  if (/if\s*\(\s*!session\s*\)\s*return\s*<Navigate\s+to=["']\/login/.test(componentText)) return { boundary: 'component_session_redirect', evidence: 'Page component explicitly redirects when no session exists; verify its data operations remain server-authorized.' }
  if (path === '/upgrade') return { boundary: 'public_checkout_surface', evidence: 'Plan details are viewable publicly; checkout action redirects anonymous users to login before creating checkout.' }
  if (path && /^\/(?:lead(?:\/|$)|leads$)/.test(path)) return { boundary: 'public_lead_capture', evidence: 'Public lead-capture form; verify strict server-side field validation, abuse controls and tenant assignment.' }
  if (path === '*') return { boundary: 'public_not_found', evidence: 'Fallback not-found page; its links lead to public home or the guarded app.' }
  if (/Navigate/.test(elementText)) return { boundary: 'redirect_only', evidence: 'Route redirects; authorization is determined by the destination route.' }
  if (path && /^\/(?:quote|sign|join)\//.test(path)) return { boundary: 'token_or_invitation_surface', evidence: 'URL contains a capability/invitation token; server-side token scope, expiry and single-use rules require endpoint tests.' }
  if (path && /^\/(?:login|signup|forgot-password|update-password|auth\/callback)$/.test(path)) return { boundary: 'public_auth_entry', evidence: 'Authentication entry/callback route; verify rate limits, redirect allowlists and session transitions.' }
  if (path && /^\/(?:privacy|terms|cookies|contact|pricing|growth|answers|compare|resources|industry|knowledge)(?:\/|$)/.test(path)) return { boundary: 'public_content', evidence: 'Public content route; verify only intended public data is exposed.' }
  if (path === '/' || path === '/v1') return { boundary: 'public_entry_or_redirect', evidence: 'Public homepage/payment-return entry; verify return references server-side.' }
  if (path === '/book' || path?.startsWith('/book/')) return { boundary: 'public_booking_surface', evidence: 'Public booking surface; verify published availability and booking writes server-side.' }
  return { boundary: 'unclassified_review_required', evidence: 'No explicit route-level authorization boundary identified by this inventory.' }
}

const inventory = routes.map((route) => {
  const pathAttr = attribute(route, 'path')
  const path = stringValue(pathAttr)
  const pathExpression = path === null && pathAttr ? expressionText(pathAttr) : null
  const elementAttr = attribute(route, 'element')
  const elementText = expressionText(elementAttr)
  const ancestors = ancestorRoutes(route)
  const access = classify(path, elementText, ancestors, pageSource(elementText))
  return {
    path: path ?? (pathExpression ? `[dynamic ${pathExpression}]` : '[index or pathless]'),
    line: lineOf(route),
    elementEvidence: elementText.slice(0, 240),
    ancestorPaths: ancestors.map((a) => stringValue(attribute(a, 'path')) ?? '[dynamic/pathless]').reverse(),
    boundary: access.boundary,
    evidence: access.evidence,
    reviewStatus: 'REVIEW_REQUIRED',
  }
}).sort((a, b) => a.line - b.line)

const summary = inventory.reduce((counts, route) => {
  counts[route.boundary] = (counts[route.boundary] ?? 0) + 1
  return counts
}, {})
const requiredPaths = ['/app', '/login', '/signup', '/quote/:token', '/sign/:token']
const missingRequiredPaths = requiredPaths.filter((path) => !inventory.some((route) => route.path === path))
const requiredGuardedPaths = ['/owner-insights', '/field-location', '/builder', '/platform-ops', '/riverways-admin']
const guardedBoundaries = new Set(['inherited_require_auth', 'explicit_require_auth', 'component_session_redirect'])
const unguardedSensitiveRoutes = requiredGuardedPaths.filter((path) => {
  const route = inventory.find((item) => item.path === path)
  return !route || !guardedBoundaries.has(route.boundary)
})
if (!inventory.length || missingRequiredPaths.length || unguardedSensitiveRoutes.length) {
  console.error(JSON.stringify({
    error: 'Route inventory incomplete or sensitive route lacks an authentication boundary',
    routeCount: inventory.length,
    missingRequiredPaths,
    unguardedSensitiveRoutes,
  }, null, 2))
  process.exit(1)
}
console.log(JSON.stringify({
  schema_version: 1,
  source: file,
  routes: inventory.length,
  summary,
  missingRequiredPaths,
  requiredGuardedPaths,
  unguardedSensitiveRoutes,
  interpretation: 'Discovery only. REVIEW_REQUIRED is intentional until each route is linked to server-side checks and adversarial tests.',
  inventory,
}, null, 2))
