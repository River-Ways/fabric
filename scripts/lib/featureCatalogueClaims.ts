/**
 * Validates catalogue claims against the repository.
 *
 * A feature may only be `available` if the route it advertises is registered,
 * the tool and module it names exist, and the module gate can let a customer
 * in. This reads the real catalogue and the real migrations, so a stale claim
 * fails here rather than in a customer's browser.
 */
import { readFileSync, readdirSync } from 'node:fs'
import { join } from 'node:path'
import { FEATURES } from '../../src/lib/featureCatalogue'

export type CatalogueClaim = {
  key: string
  name: string
  route: string
  routeOk: boolean
  toolKey: string
  toolOk: boolean
  moduleKey: string
  moduleSeeded: boolean
  moduleTiered: boolean
  moduleReady: boolean | null
  verdict: string
}

export type CatalogueClaimsReport = {
  rows: CatalogueClaim[]
  failures: CatalogueClaim[]
  gated: CatalogueClaim[]
  untiered: CatalogueClaim[]
}

export function validateFeatureCatalogue(root: string): CatalogueClaimsReport {
  const read = (path: string) => readFileSync(join(root, path), 'utf8')

  const app = read('src/App.tsx')
  const toolAccess = read('src/lib/useToolAccess.ts')

  const registeredPaths = new Set(
    [...app.matchAll(/path="([^"]+)"/g)].map((match) => match[1]),
  )
  const redirected = new Set(
    [...app.matchAll(/<Route path="([^"]+)" element=\{<Navigate to=/g)].map((match) => match[1]),
  )
  const toolKeys = new Set([...toolAccess.matchAll(/\bkey: '([a-z_]+)'/g)].map((m) => m[1]))

  const moduleReady = new Map<string, boolean>()
  const moduleTiered = new Set<string>()
  const migrationsDir = join(root, 'supabase/migrations')
  for (const name of readdirSync(migrationsDir).filter((file) => file.endsWith('.sql')).sort()) {
    const sql = readFileSync(join(migrationsDir, name), 'utf8')
    if (sql.includes('module_status')) {
      for (const match of sql.matchAll(/\(\s*'([a-z_]+)'\s*,\s*(true|false)\s*,/g)) {
        moduleReady.set(match[1], match[2] === 'true')
      }
      for (const match of sql.matchAll(
        /update\s+module_status\s+set\s+ready\s*=\s*(true|false)\s+where\s+module_key\s*=\s*'([a-z_]+)'/gi,
      )) {
        moduleReady.set(match[2], match[1] === 'true')
      }
    }
    if (sql.includes('module_plan_tiers')) {
      for (const match of sql.matchAll(/\(\s*'([a-z_]+)'\s*,\s*\d/g)) moduleTiered.add(match[1])
    }
  }

  const routeRegistered = (route: string) => {
    const nested = route.startsWith('/app/') ? route.slice('/app/'.length) : null
    if (registeredPaths.has(route)) return true
    if (nested && registeredPaths.has(nested)) return true
    return redirected.has(route)
  }

  const rows: CatalogueClaim[] = FEATURES
    .filter((feature) => feature.status === 'available')
    .map((feature) => {
      const route = feature.route ?? ''
      const toolKey = feature.toolKey ?? ''
      const moduleKey = feature.moduleKey ?? ''
      const routeOk = route ? routeRegistered(route) : false
      const toolOk = toolKey ? toolKeys.has(toolKey) : true
      const moduleSeeded = moduleKey ? moduleReady.has(moduleKey) : true
      const ready = moduleKey ? moduleReady.get(moduleKey) ?? null : null

      const problems: string[] = []
      if (!route) problems.push('no route')
      else if (!routeOk) problems.push('route not registered')
      if (!toolOk) problems.push('unknown tool')
      if (!moduleSeeded) problems.push('module not seeded')

      let verdict: string
      if (problems.length > 0) verdict = `FAIL: ${problems.join(', ')}`
      else if (ready === false) verdict = 'gated off (module not ready)'
      else if (moduleKey && !moduleTiered.has(moduleKey)) verdict = 'module has no plan tier'
      else verdict = 'ok'

      return {
        key: feature.key,
        name: feature.name,
        route,
        routeOk,
        toolKey,
        toolOk,
        moduleKey,
        moduleSeeded,
        moduleTiered: moduleKey ? moduleTiered.has(moduleKey) : true,
        moduleReady: ready,
        verdict,
      }
    })

  return {
    rows,
    failures: rows.filter((row) => row.verdict.startsWith('FAIL')),
    gated: rows.filter((row) => row.verdict.startsWith('gated off')),
    untiered: rows.filter((row) => row.verdict.includes('no plan tier')),
  }
}
