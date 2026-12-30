import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { buildInventory } from '../../../scripts/generate-route-access-inventory.mjs'

const appSource = readFileSync(resolve('src/App.tsx'), 'utf8')
const inventory = buildInventory(appSource)
const routesAt = (path: string) =>
  inventory.routes.filter((route: { pathPattern: string; index: boolean }) =>
    route.pathPattern === path && !route.index,
  )

describe('Avenize application route inventory', () => {
  it('accounts for static, nested, index and generated legacy route declarations', () => {
    expect(inventory.summary).toMatchObject({
      staticRouteDefinitions: 183,
      rootLevelStaticRoutes: 44,
      nestedRoutes: 138,
      indexRoutes: 1,
      generatedLegacyAliases: 28,
      totalRouteDefinitions: 211,
      uniqueNonIndexPathPatterns: 210,
      duplicatePathGroups: 0,
      conflictingPathGroups: 0,
    })
  })

  it('has no duplicate path definitions after legacy alias reconciliation', () => {
    expect(inventory.duplicatePaths).toEqual([])
    expect(inventory.routeConflicts).toEqual([])
  })

  it('preserves the public Help Center and removes its conflicting app alias', () => {
    expect(routesAt('/knowledge')).toHaveLength(1)
    expect(routesAt('/knowledge')[0]).toMatchObject({
      component: 'HelpCenter',
      wrapper: 'error-boundary-only',
      requiresAuthentication: false,
    })
  })

  it('routes the dashboard alias directly to the authenticated app shell', () => {
    expect(routesAt('/dashboard')).toHaveLength(1)
    expect(routesAt('/dashboard')[0]).toMatchObject({
      wrapper: 'redirect',
      redirectTo: '/app',
      generated: false,
    })
  })

  it('keeps the /app parent as the authentication boundary for every child', () => {
    const appRoutes = inventory.routes.filter((route: { pathPattern: string; requiresAuthentication: boolean }) =>
      route.pathPattern === '/app' || route.pathPattern.startsWith('/app/'),
    )
    expect(routesAt('/app')[0]).toMatchObject({
      component: 'Shell',
      wrapper: 'authenticated',
      requiresAuthentication: true,
    })
    expect(appRoutes.length).toBeGreaterThan(130)
    expect(appRoutes.every((route: { requiresAuthentication: boolean }) => route.requiresAuthentication)).toBe(true)
  })

  it('records module keys separately from authentication and role checks', () => {
    expect(routesAt('/app/crm')[0]).toMatchObject({
      component: 'CRM',
      wrapper: 'module-gated',
      moduleKey: 'crm',
      requiresAuthentication: true,
    })
    expect(routesAt('/app/finance')[0]).toMatchObject({
      component: 'FinanceCenter',
      moduleKey: 'finance',
      requiresAuthentication: true,
    })
  })

  it('keeps River Ways platform administration behind explicit authentication and server allowlists', () => {
    for (const path of ['/builder', '/platform-ops', '/riverways-admin']) {
      const route = routesAt(path)[0]
      expect(route.requiresAuthentication, path).toBe(true)
      expect(route.specialBoundary, path).toContain('River Ways platform-admin allowlist')
    }
  })

  it('keeps authenticated app, platform-admin and token routes out of the public marketing sitemap', () => {
    const sitemap = readFileSync(resolve('public/sitemap.xml'), 'utf8')
    for (const path of ['/app', '/builder', '/platform-ops', '/riverways-admin', '/sign/', '/quote/']) {
      expect(sitemap, path).not.toContain(`https://avenize.com${path}`)
    }
  })

  it('marks customer token routes as token-scoped instead of anonymous data routes', () => {
    expect(routesAt('/sign/:token')[0].specialBoundary).toContain('Token-scoped authorization')
    expect(routesAt('/quote/:token')[0].specialBoundary).toContain('Token-scoped authorization')
  })

  it('expands only the intended flat legacy aliases', () => {
    expect(routesAt('/projects')[0]).toMatchObject({
      generated: true,
      redirectTo: '/app/projects',
      wrapper: 'redirect',
    })
    expect(routesAt('/crm')[0].redirectTo).toBe('/app/crm')
    expect(routesAt('/chat')[0].redirectTo).toBe('/app/chat')
    expect(routesAt('/tasks')[0].redirectTo).toBe('/app/tasks')
  })
})

describe('route inventory parser fixture', () => {
  it('recognizes nested auth, module gates, direct redirects and generated aliases', () => {
    const fixture = `
      const appRoutes = ['projects']
      const tree = (
        <Routes>
          <Route path="/knowledge" element={guarded(<HelpCenter />)} />
          <Route path="/dashboard" element={<Navigate to="/app" replace />} />
          <Route path="/app" element={guarded(<RequireAuth><Shell /></RequireAuth>)}>
            <Route index element={guarded(<Home />)} />
            <Route path="crm" element={mg('crm', <CRM />)} />
          </Route>
          {appRoutes.map(route => (
            <Route key={route} path={route} element={<Navigate to={`/app/${route}`} replace />} />
          ))}
        </Routes>
      )
    `
    const result = buildInventory(fixture)
    expect(result.routes.find((route: { pathPattern: string }) => route.pathPattern === '/app/crm')).toMatchObject({
      moduleKey: 'crm',
      requiresAuthentication: true,
    })
    expect(result.routes.find((route: { pathPattern: string; generated: boolean }) =>
      route.pathPattern === '/projects' && route.generated,
    )).toMatchObject({ redirectTo: '/app/projects' })
  })
})
