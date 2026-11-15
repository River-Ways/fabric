import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const ROOT = join(__dirname, '..', '..', '..')
const read = (path: string) => readFileSync(join(ROOT, path), 'utf8')

describe('production crash and tenant-switch regressions', () => {
  it('CRM distinguishes failed reads from a genuinely empty pipeline', () => {
    const src = read('src/pages/CRM.tsx')
    expect(src).toMatch(/if \(dealsResult\.error\) throw/)
    expect(src).toMatch(/if \(contactsResult\.error\) throw/)
    expect(src).toMatch(/finally \{\s*if \(requestId === loadRequestId\.current\) setLoading\(false\)/)
    expect(src).toMatch(/setLoadError\('We could not load your CRM data\. Please try again\.'/)
    expect(src).toMatch(/requestId !== loadRequestId\.current/)
  })

  it.each([
    ['CRMIntelligenceSurface', 'src/components/CRMIntelligenceSurface.tsx', 'callResult.error', 'briefingResult.error', 'forecastResult.error'],
    ['CRMSalesOSPanel', 'src/components/CRMSalesOSPanel.tsx', 'signalsResult.error', 'issuesResult.error'],
  ])('%s does not retain stale tenant data or ignore Supabase errors', (_name, path, ...errors) => {
    const src = read(path)
    for (const error of errors) expect(src).toContain(error)
    expect(src).toMatch(/currentRequest !== requestId\.current/)
    expect(src).toMatch(/if \(currentRequest === requestId\.current\) setLoading\(false\)/)
    expect(src).toMatch(/setLoading\(true\)[\s\S]{0,220}setLoadError\(false\)/)
  })

  it('Admin Analytics follows the active workspace and ignores stale responses', () => {
    const src = read('src/pages/AdminAnalytics.tsx')
    expect(src).toMatch(/const \{ activeBusinessId, loading: businessLoading \} = useBusiness\(\)/)
    expect(src).toMatch(/getAdminAnalytics\(businessId, timeRange\)/)
    expect(src).toMatch(/currentRequest !== requestId\.current/)
    expect(src).toMatch(/Choose a business workspace to view analytics/)
  })

  it('workspace tool curation is isolated by user and selected business', () => {
    const selection = read('src/lib/useWorkspaceSelection.ts')
    expect(selection).toMatch(/STORAGE_KEY = \(userId: string, businessId: string\)/)
    expect(selection).toMatch(/\.eq\('user_id', userId\)[\s\S]{0,100}\.eq\('business_id', businessId\)/)
    expect(selection).toMatch(/onConflict: 'user_id,business_id'/)
    expect(selection).toMatch(/hasDirectStaffIdentityForBusiness\(activeStaff, businessId\)/)
    expect(selection).toMatch(/businessId === legacyHomeBusinessId/)
    expect(selection).not.toMatch(/business_id:\s*staff\??\.business_id/)

    const onboarding = read('src/pages/Onboarding.tsx')
    expect(onboarding).toMatch(/business_id: businessId,[\s\S]{0,120}onConflict: 'user_id,business_id'/)

    const migration = read('supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_workspace_selection_per_business.sql')
    expect(migration).toMatch(/UNIQUE \(user_id, business_id\)/)
    expect(migration).toMatch(/COALESCE\(s\.active, true\)/)
    expect(migration).toMatch(/COALESCE\(s\.is_active, true\)/)
  })

  it('workspace-derived plan, flag, branding and marketplace state waits for business verification', () => {
    const businessContext = read('src/lib/BusinessContext.tsx')
    expect(businessContext).toMatch(/return ctx \? ctx\.activeBusinessId : staff\?\.business_id/)
    expect(businessContext).toMatch(/visibleActiveBusinessId = contextReady \? activeBusinessId : null/)
    expect(businessContext).toMatch(/auditLogger\.setBusinessContext\(visibleActiveBusinessId, userId\)/)

    for (const path of [
      'src/lib/useEntitlement.ts',
      'src/lib/useFeatureFlag.ts',
      'src/lib/useMarketplaceCommercials.ts',
      'src/lib/BrandingContext.tsx',
    ]) {
      const source = read(path)
      expect(source).toContain('businessLoading')
      expect(source).toContain('useBusiness()')
    }

    const usage = read('src/lib/useUsageTracking.ts')
    expect(usage).toMatch(/!activeStaff\?\.id/)
  })

  it('analytics queries stay tenant-scoped and use the live event schema', () => {
    const src = read('src/lib/eventTracker.ts')
    expect(src).toMatch(/from\('analytics_events'\)[\s\S]{0,300}\.eq\('business_id', businessId\)/)
    expect(src).not.toMatch(/from\('user_activity_daily'\)/)
    expect(src).not.toMatch(/\.select\(['\"][^'\"]*user:staff\(/)
    expect(src).toMatch(/normalizeStoredAnalyticsEvent/)
  })

  it('page errors are isolated and error reporting is best-effort', () => {
    const app = read('src/App.tsx')
    expect(app).toMatch(/function RouteErrorBoundary\([\s\S]{0,240}<ErrorBoundary key=\{businessId \?\? 'no-business'\} businessId=\{businessId\}/)
    expect(app).toMatch(/function guarded\(el: React\.ReactElement\)[\s\S]{0,120}return <RouteErrorBoundary>\{el\}<\/RouteErrorBoundary>/)
    expect(app).toMatch(/function mg\(module: ModuleKey, el: React\.ReactElement\)[\s\S]{0,120}return guarded\(<RequireModule/)
    expect(app).toMatch(/path="crm" element=\{mg\('crm', <CRM \/>\)\}/)

    const boundary = read('src/components/ErrorBoundary.tsx')
    expect(boundary).toMatch(/logPlatformError\([\s\S]{0,400}businessId: this\.props\.businessId/)
    expect(boundary).toMatch(/\.catch\(\(reportingError\) =>/)
    expect(boundary).toMatch(/Please try again\. If this keeps happening, share the reference ID/)
  })
})
