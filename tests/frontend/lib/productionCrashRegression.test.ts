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
    expect(src).toMatch(/get_current_membership/)
    expect(src).toMatch(/membership\.business_id === businessId/)
    expect(src).not.toMatch(/activeBusinessId \?\? staff\?\.business_id/)
  })

  it('module access, feature flags and usage telemetry follow the verified workspace', () => {
    const moduleAccess = read('src/lib/useModuleAccess.ts')
    expect(moduleAccess).toMatch(/const \{ activeBusinessId, loading: businessLoading \} = useBusiness\(\)/)
    expect(moduleAccess).toMatch(/p_business_id: activeBusinessId/)
    expect(moduleAccess).not.toMatch(/staff\??\.business_id/)

    const featureFlags = read('src/lib/useFeatureFlag.ts')
    expect(featureFlags).toMatch(/p_business_id: activeBusinessId/)
    expect(featureFlags).not.toMatch(/staff\.business_id/)

    const usage = read('src/lib/useUsageTracking.ts')
    expect(usage).toMatch(/business_id: activeBusinessId/)
    expect(usage).not.toMatch(/staff\.business_id/)
  })

  it('entitlements and marketplace commercial access follow the active business', () => {
    const entitlements = read('src/lib/useEntitlement.ts')
    expect(entitlements).toMatch(/const \{ activeBusinessId, loading: businessLoading \} = useBusiness\(\)/)
    expect(entitlements).not.toMatch(/staff\??\.business_id/)
    expect(entitlements).toMatch(/emitEntitlementGranted\(normalizePlan\(next\.plan\), businessId\)/)

    const marketplace = read('src/lib/useMarketplaceCommercials.ts')
    expect(marketplace).toMatch(/p_business_id: activeBusinessId/)
    expect(marketplace).toMatch(/request !== requestId\.current/)
    expect(marketplace).not.toMatch(/staff\.business_id/)

    const branding = read('src/lib/BrandingContext.tsx')
    expect(branding).toMatch(/activeBusinessId, loading: businessLoading/)
    expect(branding).toMatch(/\.eq\('business_id', businessId\)/)
    expect(branding).not.toMatch(/staff\.business_id/)

    const crm = read('src/pages/CRM.tsx')
    expect(crm).toMatch(/role: businessRole, staffId: activeStaffId/)
    expect(crm).not.toMatch(/staff\?\.business_id/)
    expect(crm).not.toMatch(/staff\?\.id/)
  })

  it('tool access is resolved from the active business membership and fails closed', () => {
    const access = read('src/lib/useToolAccess.ts')
    expect(access).toMatch(/supabase\.rpc\('get_current_membership'\)/)
    expect(access).toMatch(/membership\.business_id === businessId && membership\.is_active === true/)
    expect(access).toMatch(/resolveBusinessTools\(activeBusinessId, membership\.id\)/)
    expect(access).toMatch(/hasAccess: false, error: 'Failed to verify tool access'/)
    expect(access).not.toMatch(/staff\.business_id/)
    expect(access).not.toMatch(/setHasAccess\(true\)[\s\S]{0,100}catch/)
  })

  it('experience context derives role and company profile from the active business', () => {
    const src = read('src/lib/useExperienceContext.ts')
    expect(src).toMatch(/const \{ activeBusinessId, loading: businessLoading \} = useBusiness\(\)/)
    expect(src).toMatch(/membership\.business_id === bid && membership\.is_active === true/)
    expect(src).toMatch(/role: activeRole/)
    expect(src).toMatch(/businessId: activeBusinessId/)
    expect(src).toMatch(/staffId: activeStaffId/)
    expect(src).not.toMatch(/staff\?\.business_id/)
  })

  it('Meetings clears old tenant data and scopes all meeting mutations', () => {
    const src = read('src/pages/Meetings.tsx')
    expect(src).toMatch(/const businessId=activeBusinessId/)
    expect(src).not.toMatch(/activeBusinessId\s*\?\?\s*staff\?\.business_id/)
    expect(src).toMatch(/setMeetings\(\[\]\)/)
    expect(src).toMatch(/\.eq\('business_id',businessId\)/)
    expect(src).toMatch(/m\.business_id!==businessId/)
    expect(src).toMatch(/createdBy:activeStaffId/)
  })

  it('Reports invalidates old workspace responses and uses active business queries', () => {
    const src = read('src/pages/Reports.tsx')
    expect(src).toMatch(/const businessId=activeBusinessId/)
    expect(src).toMatch(/const requestId=useRef\(0\)/)
    expect(src).toMatch(/request!==requestId\.current/)
    expect(src).not.toMatch(/staff\.business_id/)
  })

  it('core business dashboards and demand workflows use active workspace identity', () => {
    const dashboard = read('src/pages/Dashboard.tsx')
    expect(dashboard).toMatch(/businessId, role: businessRole, loading: experienceLoading/)
    expect(dashboard).toMatch(/composeBusinessDigest\(businessId/)
    expect(dashboard).not.toMatch(/staff\??\.business_id/)

    const leads = read('src/pages/Leads.tsx')
    expect(leads).toMatch(/convertLeadToContact\(lead, businessId, activeStaffId\)/)
    expect(leads).not.toMatch(/staff\.id/)

    const tasks = read('src/pages/Tasks.tsx')
    expect(tasks).toMatch(/staffId: activeStaffId, role: businessRole/)
    expect(tasks).toMatch(/created_by: activeStaffId/)
    expect(tasks).toMatch(/currentUserId=\{activeStaffId \?\? undefined\}/)
    expect(tasks).toMatch(/\.eq\('business_id', businessId!\)/)
    expect(tasks).not.toMatch(/staff\??\.business_id/)

    for (const path of ['src/pages/Reports.tsx', 'src/pages/SalesOrders.tsx', 'src/pages/Requests.tsx', 'src/pages/Leads.tsx']) {
      const src = read(path)
      expect(src).toMatch(/activeBusinessId/)
      expect(src).not.toMatch(/staff\??\.business_id/)
    }
  })

  it('services, vendors and presence policy use active business context', () => {
    const services = read('src/pages/Services.tsx')
    expect(services).toMatch(/activeBusinessId/)
    expect(services).not.toMatch(/staff\??\.business_id/)

    const vendors = read('src/pages/Vendors.tsx')
    expect(vendors).toMatch(/activeBusinessId/)
    expect(vendors).not.toMatch(/staff\??\.business_id/)

    const presence = read('src/components/PresencePolicyCard.tsx')
    expect(presence).toMatch(/role: businessRole/)
    expect(presence).not.toMatch(/staff\??\.business_id/)

    const persona = read('src/pages/PersonaHub.tsx')
    expect(persona).toMatch(/useExperienceContext\(\)/)
    expect(persona).not.toMatch(/staff\??\.business_id/)
  })

  it('hiring, appraisals, events and procurement use active business identity', () => {
    const recruitment = read('src/pages/Recruitment.tsx')
    expect(recruitment).toMatch(/staffId: activeStaffId, role: businessRole/)
    expect(recruitment).toMatch(/created_by: activeStaffId/)
    expect(recruitment).not.toMatch(/staff\??\.business_id/)

    const appraisals = read('src/pages/Appraisals.tsx')
    expect(appraisals).toMatch(/staffId: activeStaffId, role: businessRole/)
    expect(appraisals).toMatch(/\.eq\('business_id', businessId\)/)
    expect(appraisals).toMatch(/\.in\('staff_id', scopedStaffIds\)/)
    expect(appraisals).not.toMatch(/staff\??\.business_id/)

    const events = read('src/pages/Events.tsx')
    expect(events).toMatch(/organizer_id: activeStaffId/)
    expect(events).toMatch(/\.eq\('business_id', businessId\)/)
    expect(events).not.toMatch(/staff\??\.business_id/)

    const procurement = read('src/pages/Procurement.tsx')
    expect(procurement).toMatch(/staffId=\{activeStaffId\}/)
    expect(procurement).not.toMatch(/staff\?\.business_id/)

    const logistics = read('src/pages/Logistics.tsx')
    expect(logistics).toMatch(/activeBusinessId/)
    expect(logistics).not.toMatch(/staff\?\.business_id/)
  })

  it('HR and operational administration follow active-business authority', () => {
    const expenses = read('src/pages/ExpenseClaims.tsx')
    expect(expenses).toMatch(/staffId: activeStaffId, role: businessRole/)
    expect(expenses).toMatch(/\.eq\('business_id', businessId\)/)
    expect(expenses).not.toMatch(/staff\??\.business_id/)

    const leave = read('src/pages/LeaveManagement.tsx')
    expect(leave).toMatch(/staffId: activeStaffId, role: businessRole/)
    expect(leave).toMatch(/p_staff_id: req\.staff_id/)
    expect(leave).toMatch(/\.eq\('business_id', businessId\)/)
    expect(leave).not.toMatch(/staff\??\.business_id/)

    const approvals = read('src/pages/Approvals.tsx')
    expect(approvals).toMatch(/staffId: activeStaffId, role: businessRole/)
    expect(approvals).toMatch(/request\.business_id !== businessId/)
    expect(approvals).not.toMatch(/staff\??\.business_id/)

    const org = read('src/pages/Organization.tsx')
    expect(org).toMatch(/role: businessRole/)
    expect(org).toMatch(/\.eq\('business_id', businessId\)/)
    expect(org).not.toMatch(/staff\??\.business_id/)

    for (const path of ['src/pages/PersonaHub.tsx', 'src/pages/Services.tsx', 'src/pages/Vendors.tsx', 'src/components/PresencePolicyCard.tsx']) {
      const src = read(path)
      expect(src).not.toMatch(/staff\??\.business_id/)
    }
  })

  it('security, governance and document hubs use active-business identity', () => {
    const apiKeys = read('src/pages/APIKeys.tsx')
    expect(apiKeys).toMatch(/staffId: activeStaffId, role: businessRole/)
    expect(apiKeys).toMatch(/staff_id: activeStaffId/)
    expect(apiKeys).toMatch(/\.eq\('id', id\)\.eq\('business_id', businessId\)/)
    expect(apiKeys).not.toMatch(/staff\??\.business_id/)

    const webhooks = read('src/pages/Webhooks.tsx')
    expect(webhooks).toMatch(/staffId: activeStaffId, role: businessRole/)
    expect(webhooks).toMatch(/\.eq\('webhooks.business_id', businessId\)/)
    expect(webhooks).toMatch(/staff_id: activeStaffId/)
    expect(webhooks).not.toMatch(/staff\??\.business_id/)

    for (const path of ['src/pages/GovernanceHub.tsx', 'src/pages/ControlAuditHub.tsx']) {
      const src = read(path)
      expect(src).toMatch(/useExperienceContext\(\)/)
      expect(src).toMatch(/bid=\{businessId\}/)
      expect(src).not.toMatch(/staff\?\.business_id/)
    }

    const documents = read('src/pages/DocumentsHub.tsx')
    expect(documents).toMatch(/const businessId = activeBusinessId/)
    expect(documents).toMatch(/doc\.business_id !== businessId/)
    expect(documents).toMatch(/folder\.business_id !== businessId/)
    expect(documents).toMatch(/businessIdRef\.current !== targetBusinessId/)
    expect(documents).not.toMatch(/staff\??\.business_id/)

    const projectSettings = read('src/pages/ProjectSettings.tsx')
    expect(projectSettings).toMatch(/activeBusinessId, loading: businessLoading/)
    expect(projectSettings).not.toMatch(/staff\??\.business_id/)
  })

  it('manual automation execution is scoped to the selected business', () => {
    const automation = read('src/pages/Automations.tsx')
    expect(automation).toMatch(/\.eq\('business_id', businessId\)/)
    expect(automation).toMatch(/business_id: businessId, trigger:/)
    expect(automation).toMatch(/automation\.business_id !== businessId/)
    expect(automation).not.toMatch(/staff\?\.business_id/)

    const edge = read('supabase/functions/execute-automation/index.ts')
    expect(edge).toMatch(/resolveBusinessMembership\(userClient, user\.id, body\.business_id\)/)
    expect(edge).toMatch(/query = query\.eq\('business_id', callerBusinessId\)/)
  })

  it('Sarah edge functions require an unambiguous active business membership', () => {
    const security = read('supabase/functions/_shared/security.ts')
    expect(security).toMatch(/resolveBusinessMembership\(/)
    expect(security).toMatch(/if \(requestedBusinessId\) query = query\.eq\('business_id', requestedBusinessId\)/)
    expect(security).toMatch(/await query\.limit\(2\)/)
    expect(security).toMatch(/data\.length !== 1/)

    for (const path of [
      'supabase/functions/ask-avenize/index.ts',
      'supabase/functions/sarah-plan/index.ts',
      'supabase/functions/sarah-execute/index.ts',
      'supabase/functions/sarah-approval/index.ts',
      'supabase/functions/sarah-adjudicate/index.ts',
      'supabase/functions/sarah-delegate/index.ts',
      'supabase/functions/sarah-decision/index.ts',
      'supabase/functions/sarah-specialist-run/index.ts',
    ]) {
      const src = read(path)
      expect(src).toMatch(/resolveBusinessMembership/)
    }

    const assistant = read('src/pages/AskAvenize.tsx')
    expect(assistant).toMatch(/business_id: businessId/)
    expect(assistant).toMatch(/executeSarahPlanNode\(businessId/)
    expect(assistant).toMatch(/requestSarahApproval\(businessId/)
    expect(assistant).not.toMatch(/staff\?\.business_id/)
  })

  it('audit events retain the workspace active when the event was queued', () => {
    const audit = read('src/lib/auditLogger.ts')
    expect(audit).toMatch(/setBusinessContext\(businessId: string \| null, userId: string \| null\)/)
    expect(audit).toMatch(/businessId: entry\.businessId !== undefined/)
    expect(audit).toMatch(/p_business_id: entry\.businessId !== undefined \? entry\.businessId : this\.cachedBusinessId/)
    expect(audit).not.toMatch(/\.maybeSingle\(\)[\s\S]{0,100}cachedBusinessId = staff\?\.business_id/)

    const context = read('src/lib/BusinessContext.tsx')
    expect(context).toMatch(/auditLogger\.setBusinessContext\(visibleActiveBusinessId, userId\)/)
  })

  it('sensitive HR, export, SSO and finance pages follow the active business', () => {
    const payroll = read('src/pages/Payroll.tsx')
    expect(payroll).toMatch(/staffId: activeStaffId, role: businessRole/)
    expect(payroll).toMatch(/\.eq\('business_id', businessId\)/)
    expect(payroll).not.toMatch(/staff\??\.business_id/)
    expect(payroll).not.toMatch(/staff\??\.id/)

    const exports = read('src/pages/DataExport.tsx')
    expect(exports).toMatch(/getUserExports\(businessId, 50\)/)
    expect(exports).toMatch(/exportRecord\.business_id !== businessId/)
    expect(exports).toMatch(/businessId \}/)
    expect(exports).not.toMatch(/staff\??\.business_id/)

    const audit = read('src/lib/auditLogger.ts')
    expect(audit).toMatch(/getUserExports\(businessId: string, limit = 20\)/)
    expect(audit).toMatch(/\.eq\('business_id', businessId\)/)

    const roleSettings = read('src/pages/RoleSettings.tsx')
    expect(roleSettings).toMatch(/activeBusinessId, loading: businessLoading/)
    expect(roleSettings).toMatch(/saveBusinessApprovalConfig\(businessId, approvalCfg\)/)
    expect(roleSettings).not.toMatch(/staff\??\.business_id/)

    const sso = read('src/pages/SSOSettings.tsx')
    expect(sso).toMatch(/activeBusinessId, loading: businessLoading/)
    expect(sso).not.toMatch(/staff\??\.business_id/)

    const departments = read('src/pages/Departments.tsx')
    expect(departments).toMatch(/activeBusinessId, loading: businessLoading/)
    expect(departments).toMatch(/\.eq\('id', editingTeam\.id\)\.eq\('business_id', businessId\)/)
    expect(departments).not.toMatch(/staff\??\.business_id/)

    const cashflow = read('src/pages/CashFlow.tsx')
    expect(cashflow).toMatch(/\.eq\('business_id', businessId\)/)
    expect(cashflow).not.toMatch(/staff\??\.business_id/)

    const quotes = read('src/pages/Quotes.tsx')
    expect(quotes).toMatch(/staffId: activeStaffId/)
    expect(quotes).toMatch(/quote\.business_id !== businessId/)
    expect(quotes).not.toMatch(/staff\??\.business_id/)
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
  it('experience tool helpers cannot bypass the active business plan for privileged roles', () => {
    const src = read('src/lib/useExperienceContext.ts')
    expect(src).toContain('authorizedTools.includes(key)')
    expect(src).not.toContain('isPrivileged || authorizedTools.includes(key)')
  })

})
