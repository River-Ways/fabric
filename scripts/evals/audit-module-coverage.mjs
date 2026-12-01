#!/usr/bin/env node
import { readFile } from 'node:fs/promises'
import { access } from 'node:fs/promises'

const root = new URL('../../', import.meta.url)
const inventory = JSON.parse(await readFile(new URL('./module-coverage.json', import.meta.url), 'utf8'))
const app = await readFile(new URL('../../src/App.tsx', import.meta.url), 'utf8')
const accessSource = await readFile(new URL('../../src/lib/useModuleAccess.ts', import.meta.url), 'utf8')
const typeStart = accessSource.indexOf('export type ModuleKey =')
const typeEnd = accessSource.indexOf('\n\ninterface ModuleAccess', typeStart)
const moduleType = typeStart >= 0 && typeEnd > typeStart ? accessSource.slice(typeStart, typeEnd) : ''
const declaredKeys = new Set([...moduleType.matchAll(/'([a-z_]+)'/g)].map(match => match[1]))
const failures = []
const rows = []
const seen = new Set()

async function exists(path) {
  try { await access(new URL(path, root)); return true } catch { return false }
}
function routeLine(path) {
  return app.split('\n').find(line => line.includes('path="' + path + '"')) ?? ''
}

for (const item of inventory.modules ?? []) {
  if (!item.key || seen.has(item.key)) failures.push('Missing or duplicate module key: ' + (item.key ?? '(empty)'))
  seen.add(item.key)
  const pageExists = await exists(item.page)
  const keyDeclared = declaredKeys.has(item.key)
  const importExists = app.includes("import('./pages/" + item.component + "')")
  const line = routeLine(item.route)
  const routeExists = Boolean(line)
  const routeGuarded = line.includes("mg('" + item.key + "'")
  const status = !pageExists || !importExists || !routeExists || !keyDeclared
    ? 'SOURCE_OR_ROUTE_GAP'
    : routeGuarded ? 'SOURCE_PRESENT_ROUTE_GUARDED_UNVERIFIED' : 'ROUTE_GUARD_REVIEW'
  if (!pageExists) failures.push(item.key + ': page component missing: ' + item.page)
  if (!importExists) failures.push(item.key + ': lazy page import missing for ' + item.component)
  if (!routeExists) failures.push(item.key + ': canonical route missing: ' + item.route)
  if (!keyDeclared) failures.push(item.key + ': missing from ModuleKey declaration')
  rows.push({key:item.key,label:item.label,pageExists,importExists,routeExists,keyDeclared,routeGuarded,status,journey:item.journey,requiredChecks:item.checks})
}

const guardReview = rows.filter(row => row.status === 'ROUTE_GUARD_REVIEW').map(row => row.key)
const result = {
  schema:'avenize.module-evaluation-audit.v1',
  verdict: failures.length ? 'FAIL' : guardReview.length ? 'REVIEW_REQUIRED' : 'SOURCE_INVENTORY_VALID',
  total:rows.length,
  sourceAndRouteGaps:rows.filter(row=>row.status==='SOURCE_OR_ROUTE_GAP').length,
  routeGuardReview:guardReview,
  notEvaluated:rows.length,
  failures,
  modules:rows,
  note:'This static audit checks source/import/route/module-key presence only. It does not execute workflows, prove database behavior, prove authorization, or certify feature completeness.'
}
console.log(JSON.stringify(result,null,2))
if (failures.length) process.exit(1)
