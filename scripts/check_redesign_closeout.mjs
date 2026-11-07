import fs from 'node:fs'
import path from 'node:path'

const root = process.cwd()
const required = [
  'src/styles/avenize-design-constitution.css',
  'src/styles/avenize-brand.css',
  'src/pages/LandingCanonical.tsx',
  'src/pages/Onboarding.tsx',
  'src/pages/BusinessHomeExperience.tsx',
  'src/components/Shell.tsx',
  'src/pages/AskAvenize.tsx',
  'src/components/AvenizeState.tsx',
  'src/components/AvenizePageHeader.tsx',
  'src/components/AvenizeSegmentedControl.tsx',
  'src/pages/Vendors.tsx',
  'src/pages/Recruitment.tsx',
  'src/pages/DocumentsHub.tsx',
  'src/pages/LeaveManagement.tsx',
  'tests/ux/public-theme.spec.ts',
  'src/lib/languageRegistry.ts',
  'src/lib/currencyCatalog.ts',
  'src/lib/timezoneCatalog.ts',
  'tests/frontend/lib/localeContext.test.tsx',
  'tests/frontend/lib/avenizeState.test.tsx',
  'tests/frontend/lib/avenizeSegmentedControl.test.tsx',
  'AVENIZE-DESIGN-CONSTITUTION.md',
]
const missing = required.filter(file => !fs.existsSync(path.join(root, file)))
const appRoutesSource = fs.readFileSync(path.join(root, 'src/App.tsx'), 'utf8')
const shellSource = fs.readFileSync(path.join(root, 'src/components/Shell.tsx'), 'utf8')
const declaredRoutes = new Set([...appRoutesSource.matchAll(/<Route\s+(?:\n\s*)?path=["']([^"']+)["']/g)].map(match => match[1]))
const navigationTargets = [...shellSource.matchAll(/\bto(?:=|:)\s*["']([^"']+)["']/g)]
  .map(match => match[1])
  .filter(target => target.startsWith('/app/'))
const missingNavigationTargets = [...new Set(navigationTargets)]
  .filter(target => !declaredRoutes.has(target.slice('/app/'.length)) && !declaredRoutes.has(target))
const legacyPaths = ['src/pages/LandingEnhanced.tsx', 'src/pages/Landing.tsx']
const legacyBridge = 'src/main.tsx'
const legacyMissing = legacyPaths.filter(file => fs.existsSync(path.join(root, file)))
const mainSource = fs.readFileSync(path.join(root, legacyBridge), 'utf8')
const bridgePresent = mainSource.includes('MarketingLaunchBridge')
if (missingNavigationTargets.length) console.error('Navigation targets without app routes:', missingNavigationTargets.join(', '))
if (missing.length || legacyMissing.length || bridgePresent || missingNavigationTargets.length) {
  if (missing.length) console.error('Missing redesign files:', missing.join(', '))
  if (legacyMissing.length) console.error('Retired landing files still present:', legacyMissing.join(', '))
  if (bridgePresent) console.error('Retired MarketingLaunchBridge still wired in src/main.tsx')
  process.exit(1)
}

const brand = fs.readFileSync(path.join(root, 'src/styles/avenize-brand.css'), 'utf8')
const redesign = fs.readFileSync(path.join(root, 'src/styles/avenize-design-constitution.css'), 'utf8')
const refinement = fs.readFileSync(path.join(root, 'src/styles/avenize-design-refinement.css'), 'utf8')
const homepageSource = fs.readFileSync(path.join(root, 'src/styles/avenize-homepage-excellence.css'), 'utf8')
const wranglerSource = fs.readFileSync(path.join(root, 'wrangler.jsonc'), 'utf8')
const stateSource = fs.readFileSync(path.join(root, 'src/components/AvenizeState.tsx'), 'utf8')
const commandCenterSource = fs.readFileSync(path.join(root, 'src/components/BusinessCommandCenter.tsx'), 'utf8')
const inventorySource = fs.readFileSync(path.join(root, 'src/pages/InventoryNigeria.tsx'), 'utf8')
const accountingSource = fs.readFileSync(path.join(root, 'src/pages/Accounting.tsx'), 'utf8')
const campaignsSource = fs.readFileSync(path.join(root, 'src/pages/Campaigns.tsx'), 'utf8')
const meetingsSource = fs.readFileSync(path.join(root, 'src/pages/Meetings.tsx'), 'utf8')
const requestsSource = fs.readFileSync(path.join(root, 'src/pages/Requests.tsx'), 'utf8')
const executiveSource = fs.readFileSync(path.join(root, 'src/pages/ExecutiveCockpit.tsx'), 'utf8')
const sarahSource = fs.readFileSync(path.join(root, 'src/pages/AskAvenize.tsx'), 'utf8')
const vendorsSource = fs.readFileSync(path.join(root, 'src/pages/Vendors.tsx'), 'utf8')
const recruitmentSource = fs.readFileSync(path.join(root, 'src/pages/Recruitment.tsx'), 'utf8')
const documentsSource = fs.readFileSync(path.join(root, 'src/pages/DocumentsHub.tsx'), 'utf8')
const leaveSource = fs.readFileSync(path.join(root, 'src/pages/LeaveManagement.tsx'), 'utf8')
const purchaseOrdersSource = fs.readFileSync(path.join(root, 'src/pages/PurchaseOrders.tsx'), 'utf8')
const budgetsSource = fs.readFileSync(path.join(root, 'src/pages/Budgets.tsx'), 'utf8')
const customerSuccessSource = fs.readFileSync(path.join(root, 'src/pages/CustomerSuccess.tsx'), 'utf8')
const knowledgeSource = fs.readFileSync(path.join(root, 'src/pages/Knowledge.tsx'), 'utf8')
const ticketsSource = fs.readFileSync(path.join(root, 'src/pages/Tickets.tsx'), 'utf8')
const expenseClaimsSource = fs.readFileSync(path.join(root, 'src/pages/ExpenseClaims.tsx'), 'utf8')
const salesOrdersSource = fs.readFileSync(path.join(root, 'src/pages/SalesOrders.tsx'), 'utf8')
const cashFlowSource = fs.readFileSync(path.join(root, 'src/pages/CashFlow.tsx'), 'utf8')
const timeTrackingSource = fs.readFileSync(path.join(root, 'src/pages/TimeTracking.tsx'), 'utf8')
const accountingSource = fs.readFileSync(path.join(root, 'src/pages/Accounting.tsx'), 'utf8')
const financeNigeriaSource = fs.readFileSync(path.join(root, 'src/pages/FinanceNigeria.tsx'), 'utf8')
const financeCenterSource = fs.readFileSync(path.join(root, 'src/pages/FinanceCenter.tsx'), 'utf8')
const payrollSource = fs.readFileSync(path.join(root, 'src/pages/Payroll.tsx'), 'utf8')
const languageSource = fs.readFileSync(path.join(root, 'src/lib/languageRegistry.ts'), 'utf8')
const currencySource = fs.readFileSync(path.join(root, 'src/lib/currencyCatalog.ts'), 'utf8')
const localeSource = fs.readFileSync(path.join(root, 'src/lib/LocaleContext.tsx'), 'utf8')
const localeTestSource = fs.readFileSync(path.join(root, 'tests/frontend/lib/localeContext.test.tsx'), 'utf8')
const timezoneSource = fs.readFileSync(path.join(root, 'src/lib/timezoneCatalog.ts'), 'utf8')
const formatSource = fs.readFileSync(path.join(root, 'src/lib/format.ts'), 'utf8')
const settingsSource = fs.readFileSync(path.join(root, 'src/pages/Settings.tsx'), 'utf8')
const languageEntries = languageSource.match(/const entries = \[([\s\S]*?)\n\] as const/)?.[1] ?? ''
const registeredLanguageCount = (languageEntries.match(/^\s*\['/gm) ?? []).length
const registeredCurrencyCount = (currencySource.match(/\"code\": \"[A-Z]{3}\"/g) ?? []).length
const pageHeaderPages = [
  'src/pages/CRM.tsx',
  'src/pages/ProjectsNigeria.tsx',
  'src/pages/FinanceCenter.tsx',
  'src/pages/HumanResources.tsx',
  'src/pages/InventoryNigeria.tsx',
  'src/pages/Social.tsx',
  'src/pages/Operations.tsx',
  'src/pages/Campaigns.tsx',
  'src/pages/Accounting.tsx',
  'src/pages/Payments.tsx',
  'src/pages/Settings.tsx',
  'src/pages/Events.tsx',
  'src/pages/Quotes.tsx',
  'src/pages/Tasks.tsx',
  'src/pages/Calendar.tsx',
  'src/pages/Approvals.tsx',
  'src/pages/Payroll.tsx',
  'src/pages/Procurement.tsx',
  'src/pages/ExecutiveCockpit.tsx',
  'src/pages/Reports.tsx',
  'src/pages/Leads.tsx',
  'src/pages/People.tsx',
  'src/pages/Requests.tsx',
  'src/pages/Meetings.tsx',
  'src/pages/Vendors.tsx',
  'src/pages/Recruitment.tsx',
  'src/pages/DocumentsHub.tsx',
  'src/pages/LeaveManagement.tsx',
  'src/pages/PurchaseOrders.tsx',
  'src/pages/Budgets.tsx',
  'src/pages/CustomerSuccess.tsx',
  'src/pages/ExpenseClaims.tsx',
  'src/pages/SalesOrders.tsx',
  'src/pages/CashFlow.tsx',
  'src/pages/TimeTracking.tsx',
  'src/pages/FinanceNigeria.tsx',
]
const pageHeaderAdoption = pageHeaderPages.every((file) =>
  fs.readFileSync(path.join(root, file), 'utf8').includes('AvenizePageHeader')
)
const segmentedControlPages = [
  'src/pages/FinanceCenter.tsx',
  'src/pages/HumanResources.tsx',
  'src/pages/Operations.tsx',
  'src/pages/Social.tsx',
  'src/pages/Campaigns.tsx',
  'src/pages/ExecutiveCockpit.tsx',
  'src/pages/Accounting.tsx',
  'src/pages/Payments.tsx',
]
const segmentedControlAdoption = segmentedControlPages.every((file) =>
  fs.readFileSync(path.join(root, file), 'utf8').includes('AvenizeSegmentedControl')
)
const publicSkipPages = [
  'src/pages/LandingCanonical.tsx',
  'src/pages/Pricing.tsx',
  'src/pages/Contact.tsx',
  'src/pages/GrowthResources.tsx',
]
const publicSkipCoverage = publicSkipPages.every((file) => {
  const source = fs.readFileSync(path.join(root, file), 'utf8')
  return source.includes('av-skip-link') && source.includes('id="avenize-public-main"')
})
const checks = [
  ['Hanken product font', /--av-font-product:\s*['"]Hanken Grotesk Variable['"]/i.test(fs.readFileSync(path.join(root, 'src/styles/avenize-visual-system.css'), 'utf8'))],
  ['design constitution wired', /avenize-design-constitution\.css/.test(brand)],
  ['approved Obsidian and Electric Lime public identity', /--av-home-accent:\s*#C6F36A/i.test(homepageSource) && /background:\s*#171D20/i.test(homepageSource)],
  ['purposeful cinematic motion and reduced-motion parity', /av-business-halo-breathe/.test(homepageSource) && /av-business-ring-turn/.test(homepageSource) && /prefers-reduced-motion/.test(homepageSource)],
  ['authenticated shell shares the global brand atmosphere', /data-avenize-shell/.test(homepageSource) && /html\.dark \[data-avenize-shell/.test(homepageSource)],
  ['Cloudflare preview config is present for the preview deploy command', /"previews":\s*\{\s*\}/.test(wranglerSource)],
  ['isolated Cloudflare workers.dev preview URLs are enabled', /"preview_urls":\s*true/.test(wranglerSource)],
  ['authenticated desktop and mobile shell use intentional glass chrome', /\.av-shell-sidebar[\s\S]*?backdrop-filter: blur\(18px\) saturate\(125%\) !important/.test(homepageSource) && /\.av-shell-header[\s\S]*?backdrop-filter: blur\(16px\) saturate\(120%\) !important/.test(homepageSource) && /\.av-shell-nav[\s\S]*?backdrop-filter: blur\(18px\) saturate\(125%\) !important/.test(homepageSource)],
  ['mobile active navigation has a visible brand indicator', /\.av-shell-nav a\[aria-current="page"\]::before/.test(homepageSource)],
  ['desktop shell navigation and command controls meet 44px target baseline', /\.av-shell-sidebar nav a[\s\S]*?min-height: 44px/.test(homepageSource) && /\.av-shell-sidebar nav > div > button[\s\S]*?min-height: 44px !important/.test(homepageSource) && /\.av-shell-search[\s\S]*?min-height: 44px/.test(homepageSource)],
  ['shell focus treatment and reduced-motion glass fallback', /\.av-shell-search:focus-visible/.test(homepageSource) && /backdrop-filter: none !important/.test(homepageSource)],
  ['mobile reduced motion', /prefers-reduced-motion/.test(redesign)],
  ['four-state classes', /av-state-loading/.test(redesign) && /av-state-error/.test(redesign) && /av-state-empty/.test(redesign)],
  // PR #393 removed the floating Sarah panel (a duplicate, shallower assistant)
  // and made AskAvenize the single canonical Sarah surface. The invariant is now
  // "one Sarah surface", so the retired component must stay gone.
  ['Sarah canonical surface', !fs.existsSync(path.join(root, 'src/components/SarahChat.tsx')) && fs.existsSync(path.join(root, 'src/pages/AskAvenize.tsx'))],
  ['home orientation surface', /data-avenize-home/.test(fs.readFileSync(path.join(root, 'src/pages/BusinessHomeExperience.tsx'), 'utf8'))],
  ['home does not claim all-clear without health data', /health == null \? 'data unavailable'/.test(commandCenterSource) && /business health snapshot is unavailable/.test(commandCenterSource)],
  ['inventory loading, error and empty states', /AvenizeState kind="loading"/.test(inventorySource) && /AvenizeState kind="error"/.test(inventorySource) && /kind=\{products.length === 0/.test(inventorySource)],
  ['accounting loading, error and first-use states', /AvenizeState compact kind="loading"/.test(accountingSource) && /AvenizeState compact kind="error"/.test(accountingSource) && /kind="first-use"/.test(accountingSource)],
  ['accounting does not report zero before ledger setup', /accounts.length===0\?/.test(accountingSource) && /Financial statements are not shown as zero/.test(accountingSource)],
  ['campaign loading and first-use states', /AvenizeState compact kind="loading"/.test(campaignsSource) && /kind="first-use"/.test(campaignsSource)],
  ['meetings loading, error and contextual empty states', /AvenizeState kind="loading"/.test(meetingsSource) && /AvenizeState kind="error"/.test(meetingsSource) && /kind=\{query \? "no-results" : "first-use"\}/.test(meetingsSource)],
  ['requests shared loading state', /AvenizeState compact kind="loading"/.test(requestsSource)],
  ['executive cockpit shared loading and error states', /AvenizeState kind="loading"/.test(executiveSource) && /AvenizeState kind="error"/.test(executiveSource)],
  ['Sarah shared header and history loading state', /AvenizePageHeader/.test(sarahSource) && /AvenizeState compact kind="loading"/.test(sarahSource)],
  ['Sarah semantic action contrast', /text-\[var\(--av-on-primary\)\]/.test(sarahSource) && /background: 'var\(--av-primary\)'/.test(sarahSource)],
  ['vendor fetch errors do not masquerade as an empty supplier list', /setLoadError/.test(vendorsSource) && /AvenizeState kind="error"/.test(vendorsSource) && !/setVendors\(\[\]\)/.test(vendorsSource)],
  ['recruitment postings and applications expose independent load failures', /postingsError/.test(recruitmentSource) && /applicationsError/.test(recruitmentSource) && /AvenizeState kind="error"/.test(recruitmentSource)],
  ['document search filters rendered folders and documents', /filteredFolders\.map/.test(documentsSource) && /filteredDocuments\.map/.test(documentsSource) && /kind="no-results"/.test(documentsSource)],
  ['document source failures remain distinct from empty library state', /setLoadError/.test(documentsSource) && /setFolderError/.test(documentsSource) && !/setDocuments\(\[\]\)/.test(documentsSource)],
  ['leave balances, requests and approvals fail visibly on source errors', /typesError/.test(leaveSource) && /balancesError/.test(leaveSource) && /requestsError/.test(leaveSource) && /approvalsError/.test(leaveSource) && /AvenizeState kind="error"/.test(leaveSource)],
  ['purchase orders preserve data and fail visibly when order or reference queries fail', /poRes\.error/.test(purchaseOrdersSource) && /venRes\.error/.test(purchaseOrdersSource) && /prodRes\.error/.test(purchaseOrdersSource) && /AvenizeState kind="error"/.test(purchaseOrdersSource)],
  ['budgets fail closed when budget, department or cost-centre data fails', /budgetError/.test(budgetsSource) && /deptError/.test(budgetsSource) && /ccError/.test(budgetsSource) && /AvenizeState kind="error"/.test(budgetsSource)],
  ['customer success checks all customer, owner and action sources before rendering', /error: ae/.test(customerSuccessSource) && /error: ce/.test(customerSuccessSource) && /error: se/.test(customerSuccessSource) && /error: ace/.test(customerSuccessSource) && /AvenizeState kind="error"/.test(customerSuccessSource)],
  ['knowledge spaces and pages preserve the existing tree when source reads fail', /setLoadError/.test(knowledgeSource) && /error\) throw error/.test(knowledgeSource) && /AvenizeState kind="error"/.test(knowledgeSource) && !/setPages\(\[\]\)\s*\}\s*catch/.test(knowledgeSource)],
  ['support ticket, assignee and conversation query failures are not rendered as empty states', /staffError/.test(ticketsSource) && /replyError/.test(ticketsSource) && /setLoadError/.test(ticketsSource) && /AvenizeState kind="error"/.test(ticketsSource) && !/setTickets\(\[\]\)\s*\}\s*catch/.test(ticketsSource)],
  ['expense claims check sources and scope both claims and approvals to the active business', /categoriesError/.test(expenseClaimsSource) && /claimsError/.test(expenseClaimsSource) && /approvalsError/.test(expenseClaimsSource) && (expenseClaimsSource.match(/\.eq\('business_id', staff\.business_id\)/g) ?? []).length >= 3 && /AvenizeState/.test(expenseClaimsSource) && /AvenizePageHeader/.test(expenseClaimsSource)],
  ['sales-order read failures do not become a zero-revenue empty order book', /fetchOrdersResult/.test(salesOrdersSource) && /loadError/.test(salesOrdersSource) && /AvenizeState kind="error"/.test(salesOrdersSource) && /orders.length === 0/.test(salesOrdersSource)],
  ['cash-flow source failures do not appear as zero balances and can be retried', /setLoadError/.test(cashFlowSource) && /AvenizeState kind="error"/.test(cashFlowSource) && /onClick: \(\) => void loadData\(\)/.test(cashFlowSource) && /AvenizePageHeader/.test(cashFlowSource)],
  ['time tracking checks all reads and clears stale timer or prior-week data on successful empty results', /activeError/.test(timeTrackingSource) && /entriesError/.test(timeTrackingSource) && /summaryError/.test(timeTrackingSource) && /timesheetError/.test(timeTrackingSource) && /setActiveEntry\(null\)/.test(timeTrackingSource) && /setEntries\(\(entriesData \?\? \[\]\)/.test(timeTrackingSource) && /AvenizeState kind="error"/.test(timeTrackingSource) && /AvenizePageHeader/.test(timeTrackingSource)],
  ['accounting preserves the ledger and blocks false-zero figures on any source error', /setError\('Choose a business workspace/.test(accountingSource) && /a\.error \|\| e\.error \|\| l\.error/.test(accountingSource) && /AvenizeState compact kind="error"/.test(accountingSource) && !/setAccounts\(\[\]\)/.test(accountingSource)],
  ['Nigeria finance checks invoice and payment sources before rendering totals', /invError/.test(financeNigeriaSource) && /payError/.test(financeNigeriaSource) && /loadError/.test(financeNigeriaSource) && /AvenizeState kind="error"/.test(financeNigeriaSource) && /AvenizePageHeader/.test(financeNigeriaSource)],
  ['Finance Center checks overview and all five bank/tax/receivable sources', (financeCenterSource.match(/setLoadError/g) ?? []).length >= 6 && (financeCenterSource.match(/if \(error\) throw error/g) ?? []).length >= 5 && /AvenizeState kind="error"/.test(financeCenterSource)],
  ['payroll distinguishes run, staff and employee-line failures before presenting zero pay', /loadError/.test(payrollSource) && /staffLoadError/.test(payrollSource) && /itemsError/.test(payrollSource) && /AvenizeState kind="error"/.test(payrollSource)],
  ['app shell surface', /data-avenize-shell/.test(fs.readFileSync(path.join(root, 'src/components/Shell.tsx'), 'utf8'))],
  ['skip navigation', /av-skip-link/.test(shellSource) && /id="avenize-main-content"/.test(shellSource)],
  ['progressive navigation disclosure', /itemsToRender/.test(shellSource) && /Show all/.test(shellSource) && /aria-expanded=\{open\}/.test(shellSource)],
  ['labelled navigation landmarks', /aria-label="Primary navigation"/.test(shellSource) && /aria-label="Mobile navigation"/.test(shellSource)],
  ['shared page header adopted by thirty-six business pages', pageHeaderAdoption],
  ['shared segmented control adopted by eight modules', segmentedControlAdoption],
  ['shared page header styling', /av-page-title/.test(refinement) && /av-page-header__actions/.test(refinement)],
  ['shared segmented control styling', /av-segmented-control__item/.test(refinement) && /aria-pressed/.test(fs.readFileSync(path.join(root, 'src/components/AvenizeSegmentedControl.tsx'), 'utf8'))],
  ['segmented control selection test', /reports selection changes/.test(fs.readFileSync(path.join(root, 'tests/frontend/lib/avenizeSegmentedControl.test.tsx'), 'utf8'))],
  ['public homepage system-dark UX test', fs.existsSync(path.join(root, 'tests/ux/public-theme.spec.ts'))],
  ['public skip navigation on core marketing pages', publicSkipCoverage],
  ['40-language global registry', /GLOBAL_LANGUAGE_TARGET = 40/.test(languageSource) && registeredLanguageCount === 40],
  ['only complete language catalogs are exposed', /LIVE_LANGUAGE_CODES\.includes\(language\.code\)/.test(localeSource) && /getLiveTranslationCoverage/.test(localeTestSource)],
  ['global currency catalogue', registeredCurrencyCount >= 40 && /CURRENCY_CATALOG\.some/.test(localeSource)],
  ['browser locale and timezone defaults', /navigator\.language/.test(localeSource) && /Intl\.DateTimeFormat\(\)\.resolvedOptions\(\)\.timeZone/.test(localeSource)],
  ['complete IANA timezone catalog with fallback', /supportedValuesOf/.test(timezoneSource) && /FALLBACK_TIME_ZONES/.test(timezoneSource)],
  ['workspace timezone setting and validation', /setTimezone/.test(settingsSource) && /setTimezone/.test(localeSource) && /new Intl\.DateTimeFormat\('en', \{ timeZone: timezone \}\)/.test(localeSource)],
  ['date and time formatting respects workspace timezone', /getActiveTimeZone\(\)/.test(formatSource) && /setActiveTimeZone\(locale\.timezone\)/.test(localeSource)],
  ['timezone selection and date-format tests', /allows a valid workspace timezone/.test(localeTestSource) && /browser locale and system timezone/.test(localeTestSource)],
  ['timezone preferences translated in live catalogs', (localeSource.match(/timezoneDescription:/g) ?? []).length >= 11 && /'timezoneDescription'/.test(localeSource)],
  ['global locale and currency tests', /global language readiness registry/.test(localeTestSource) && /global currency readiness catalog/.test(localeTestSource)],
  ['complete state primitive', /type StateKind/.test(stateSource)],
  ['twelve state implementations', ['loading','first-use','empty','refreshing','saving','success','error','partial','offline','permission','not-found','no-results'].every((state) => stateSource.includes(`'${state}'`))],
  ['twelve-state accessibility and action tests', /all twelve canonical states/.test(fs.readFileSync(path.join(root, 'tests/frontend/lib/avenizeState.test.tsx'), 'utf8')) && /aria-busy/.test(fs.readFileSync(path.join(root, 'tests/frontend/lib/avenizeState.test.tsx'), 'utf8'))],
  ['complete state vocabulary', ['loading','first-use','empty','refreshing','saving','success','error','partial','offline','permission','not-found','no-results'].every((state) => fs.readFileSync(path.join(root, 'AVENIZE-DESIGN-CONSTITUTION.md'), 'utf8').includes(state))],
  ['UX constitution quality gate', /REMOVE BEFORE ADD/.test(fs.readFileSync(path.join(root, 'AVENIZE-DESIGN-CONSTITUTION.md'), 'utf8')) && /FINAL LAW/.test(fs.readFileSync(path.join(root, 'AVENIZE-DESIGN-CONSTITUTION.md'), 'utf8'))],
]
const failures = checks.filter(([, ok]) => !ok)
for (const [name, ok] of checks) console.log((ok ? 'PASS' : 'FAIL') + ' ' + name)
if (failures.length) process.exit(1)
console.log('Avenize redesign closeout static gate: PASS')
