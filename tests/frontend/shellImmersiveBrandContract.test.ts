import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const read = (path: string) => readFileSync(resolve(process.cwd(), path), 'utf8')

describe('Avenize app-shell brand continuity', () => {
  const shell = read('src/components/Shell.tsx')
  const styles = read('src/styles/avenize-design-constitution.css')
  const settings = read('src/pages/Settings.tsx')

  it('uses the liquid Avenize mark only when workspace branding is not supplied', () => {
    expect(shell).toContain('mountAvenizeLiquidMark')
    expect(shell).toContain('!branding.logo_url')
    expect(shell).toContain('role="img" aria-label="Avenize"')
    expect(shell).toContain('branding.logo_url ? <img')
  })

  it('keeps settings labels, supporting text and controls on workspace theme tokens', () => {
    expect(settings).toContain('text-[var(--av-text-muted)]')
    expect(settings).toContain('bg-[var(--av-surface-2)]')
    expect(settings).toContain('text-[var(--av-text)] px-3 py-2')
    expect(settings).not.toContain('bg-black/[0.05]')
  })

  it('keeps the Projects workspace on shared surface, text and border tokens', () => {
    const projects = read('src/pages/ProjectsNigeria.tsx')
    expect(projects).toContain('bg-[var(--av-surface-elevated)]')
    expect(projects).toContain('text-[var(--av-text)]')
    expect(projects).toContain('border-[var(--av-border)]')
    expect(projects).not.toContain('bg-white')
    expect(projects).not.toContain('text-black')
    expect(projects).not.toContain('border-black')
  })

  it('keeps Finance cards and form borders on the workspace border token', () => {
    const finance = read('src/pages/FinanceCenter.tsx')
    expect(finance).toContain('border-[var(--av-border)]')
    expect(finance).not.toContain('border-black')
  })

  it('keeps CRM, People, Meetings, Documents, Tasks and Payroll on workspace theme tokens', () => {
    const modules = [
      read('src/pages/CRM.tsx'),
      read('src/pages/HumanResources.tsx'),
      read('src/pages/Meetings.tsx'),
      read('src/pages/DocumentsHub.tsx'),
      read('src/pages/Tasks.tsx'),
      read('src/pages/Payroll.tsx'),
    ]
    for (const source of modules) {
      expect(source).not.toMatch(/bg-white|text-black|border-black|bg-gray-|text-gray-|border-gray-/)
    }
    expect(modules[0]).toContain('bg-black/50')
    expect(modules[0]).not.toContain('bg-[var(--av-surface-1)]0')
    expect(modules[1]).toContain('border-[var(--av-border)]')
    expect(modules[2]).toContain('bg-[var(--av-surface-2)]')
    expect(modules[3]).toContain('bg-[var(--av-surface-elevated)]')
    expect(modules[4]).toContain('text-[var(--av-text-muted)]')
    expect(modules[5]).toContain('bg-[var(--av-surface-2)]')
  })

  it('keeps mobile workspace navigation off-canvas without desktop width offsets', () => {
    const shell = read('src/components/Shell.tsx')
    expect(shell).toContain('mobileSidebarOpen')
    expect(shell).toContain('-translate-x-full')
    expect(shell).toContain("mobileSidebarOpen ? 'translate-x-0' : sidebarPosition === 'right' ? 'translate-x-full' : '-translate-x-full'")
    expect(shell).toContain('md:translate-x-0')
    expect(shell).toContain('md:w-60')
    expect(shell).toContain('md:w-16')
    expect(shell).toContain("window.matchMedia('(min-width: 768px)')")
    expect(shell).toContain("window.matchMedia('(max-width: 767px)')")
    expect(shell).toContain('}, [location.pathname])')
    expect(shell).toContain('Close workspace navigation')
    expect(shell).toContain('Open workspace navigation')
    expect(shell).toContain('<Menu size={20}/>')
    expect(shell).toContain('<Search size={18}/>')
    expect(shell).toContain('hidden md:inline-flex shrink-0 rounded-lg p-2 mr-1')
    expect(shell).toContain('hidden md:inline-flex mr-2 shrink-0 rounded-lg p-2')
    expect(shell).toContain('md:ml-60 md:mr-0')
    expect(shell).not.toMatch(/<aside[^>]*av-shell-sidebar[^>]*hidden md:flex/)
    expect(styles).not.toContain('[data-avenize-surface="app"] .av-shell-sidebar {\n  width: 15rem;')
    expect(styles).not.toContain('[data-avenize-surface="app"] .av-shell-sidebar { width: auto; }')
  })

  it('keeps the People directory, invite flows and role dialogs on workspace theme tokens', () => {
    const people = read('src/pages/People.tsx')
    expect(people).toContain('bg-[var(--av-surface-elevated)]')
    expect(people).toContain('text-[var(--av-text)]')
    expect(people).toContain('text-[var(--av-text-secondary)]')
    expect(people).toContain('border-[var(--av-border)]')
    expect(people).toContain('bg-[var(--av-surface-2)]')
    expect(people).not.toMatch(/bg-white|text-black|border-black|bg-gray-|text-gray-|border-gray-/)
  })

  it('keeps Reach and People workflows on shared Avenize surface, text and border tokens', () => {
    const modules = [
      read('src/pages/Leads.tsx'),
      read('src/pages/Organization.tsx'),
      read('src/pages/Recruitment.tsx'),
      read('src/pages/Appraisals.tsx'),
    ]
    for (const source of modules) {
      expect(source).toContain('var(--av-surface-2)')
      expect(source).toContain('var(--av-text)')
      expect(source).not.toMatch(/bg-white|text-black|border-black|bg-gray-|text-gray-|border-gray-/)
    }
  })

  it('keeps Operations, notifications and workforce workflows on shared theme tokens', () => {
    const modules = [
      read('src/pages/Operations.tsx'),
      read('src/pages/Notifications.tsx'),
      read('src/pages/ExpenseClaims.tsx'),
      read('src/pages/AssetManagement.tsx'),
      read('src/pages/LeaveManagement.tsx'),
      read('src/pages/Departments.tsx'),
      read('src/pages/TimeTracking.tsx'),
      read('src/pages/CompanyWall.tsx'),
    ]
    for (const source of modules) {
      expect(source).toContain('var(--av-surface')
      expect(source).not.toMatch(/bg-white|text-black|border-black|bg-gray-|text-gray-|border-gray-/)
    }
  })

  it('keeps property, procurement, automation and intelligence workflows theme-aware', () => {
    const modules = [
      read('src/pages/Properties.tsx'),
      read('src/pages/PropertyOwners.tsx'),
      read('src/pages/PropertySales.tsx'),
      read('src/pages/LeaseManagement.tsx'),
      read('src/pages/Procurement.tsx'),
      read('src/pages/Vendors.tsx'),
      read('src/pages/PurchaseOrders.tsx'),
      read('src/pages/Services.tsx'),
      read('src/pages/ResourceBooking.tsx'),
      read('src/pages/Automations.tsx'),
      read('src/pages/Knowledge.tsx'),
      read('src/pages/ExecutiveCockpit.tsx'),
      read('src/pages/IntelligenceHub.tsx'),
      read('src/pages/BusinessInfrastructure.tsx'),
      read('src/pages/MaintenanceRequests.tsx'),
    ]
    for (const source of modules) {
      expect(source).toContain('var(--av-surface')
      expect(source).not.toMatch(/bg-white|text-black|border-black|bg-gray-|text-gray-|border-gray-/)
    }
  })

  it('keeps property, procurement, automation and intelligence workspaces on shared theme tokens', () => {
    const modules = [
      read('src/pages/Properties.tsx'),
      read('src/pages/PropertyOwners.tsx'),
      read('src/pages/PropertySales.tsx'),
      read('src/pages/LeaseManagement.tsx'),
      read('src/pages/Procurement.tsx'),
      read('src/pages/Vendors.tsx'),
      read('src/pages/PurchaseOrders.tsx'),
      read('src/pages/Services.tsx'),
      read('src/pages/ResourceBooking.tsx'),
      read('src/pages/Automations.tsx'),
      read('src/pages/Knowledge.tsx'),
      read('src/pages/ExecutiveCockpit.tsx'),
      read('src/pages/IntelligenceHub.tsx'),
      read('src/pages/BusinessInfrastructure.tsx'),
      read('src/pages/MaintenanceRequests.tsx'),
    ]
    for (const source of modules) {
      expect(source).toContain('var(--av-surface')
      expect(source).not.toMatch(/bg-white|text-black|border-black|bg-gray-|text-gray-|border-gray-/)
    }
  })

  it('keeps meeting empty states readable and gates creation only on required context', () => {
    const meetings = read('src/pages/Meetings.tsx')
    const state = read('src/components/AvenizeState.tsx')
    expect(meetings).toContain('icon={!query ? <Video')
    expect(meetings).toContain('disabled={!canCreateMeeting}')
    expect(meetings).toContain('Select a workspace to enable meeting scheduling.')
    expect(meetings).toContain('action={query ?')
    expect(state).toContain('color: \'var(--av-text)\'')
    expect(state).toContain('color: \'var(--av-text-secondary)\'')
    expect(state).toContain('{icon ?? <Icon kind={kind} />}')
  })

  it('uses selective glass on navigation surfaces with accessible fallbacks', () => {
    expect(styles).toContain('Selective liquid hierarchy')
    expect(styles).toContain('backdrop-filter: blur(16px)')
    expect(styles).toContain('@media (prefers-reduced-transparency: reduce)')
    expect(styles).toContain('@media (forced-colors: active)')
  })

  it('keeps global loading, sales, reports and signature screens on Avenize tokens', () => {
    const modules = [
      read('src/App.tsx'),
      read('src/pages/SalesPerformance.tsx'),
      read('src/pages/Reports.tsx'),
      read('src/pages/ElectronicSignatures.tsx'),
    ]
    for (const source of modules) {
      expect(source).toContain('var(--av-')
    }
    expect(modules[0]).not.toMatch(/bg-white|bg-\\[#F8F9FA\\]|border-black|border-t-blue-600/)
    expect(modules[1]).not.toMatch(/bg-white|text-black|border-black|bg-black[/]/)
    expect(modules[2]).toContain('border-[var(--av-border)]')
    expect(modules[3]).toContain('grid-cols-2 lg:grid-cols-4')
    expect(modules[3]).not.toMatch(/bg-white|text-black|border-black|F8F9FA|9AA0A6/)
  })

  it('keeps booking, portal, legal and account workspaces theme-aware', () => {
    const modules = [
      read('src/pages/PublicAppointments.tsx'),
      read('src/pages/CustomerPortal.tsx'),
      read('src/pages/VendorPortal.tsx'),
      read('src/pages/HelpCenter.tsx'),
      read('src/pages/NotFound.tsx'),
      read('src/pages/Legal.tsx'),
      read('src/pages/AdminAnalytics.tsx'),
      read('src/pages/Announcements.tsx'),
      read('src/pages/Budgets.tsx'),
      read('src/pages/WorkflowBuilder.tsx'),
      read('src/pages/CurrencyExchange.tsx'),
      read('src/pages/NotificationsCenter.tsx'),
      read('src/pages/RoleSettings.tsx'),
      read('src/pages/APISettings.tsx'),
      read('src/pages/Profile.tsx'),
      read('src/pages/BrandingSettings.tsx'),
      read('src/pages/SSOSettings.tsx'),
      read('src/pages/ProjectSettings.tsx'),
      read('src/pages/PaymentSettings.tsx'),
    ]
    for (const source of modules) {
      expect(source).toContain('var(--av-')
      expect(source).not.toMatch(/bg-white|text-black|border-black|bg-gray-|text-gray-|border-gray-/)
    }
  })

  it('keeps intelligence and governance cards on shared Avenize surfaces', () => {
    const modules = [
      read('src/pages/ObserverView.tsx'),
      read('src/pages/Simulation.tsx'),
      read('src/pages/GovernanceHub.tsx'),
      read('src/pages/MigrationPipeline.tsx'),
      read('src/pages/ControlAuditHub.tsx'),
      read('src/pages/PersonaHub.tsx'),
      read('src/pages/MarketIndex.tsx'),
      read('src/pages/RealityGap.tsx'),
    ]
    for (const source of modules) {
      expect(source).toContain('var(--av-surface-elevated)')
      expect(source).not.toMatch(/bg-white/)
    }
    expect(read('src/pages/MeetingCapture.tsx')).toContain('bg-[var(--av-surface-elevated)] text-[var(--av-text)]')
  })


  it('keeps authentication, onboarding and invitation journeys on shared Avenize tokens', () => {
    const modules = [
      read('src/pages/Login.tsx'),
      read('src/pages/Signup.tsx'),
      read('src/pages/ForgotPassword.tsx'),
      read('src/pages/UpdatePassword.tsx'),
      read('src/pages/Join.tsx'),
      read('src/pages/Onboarding.tsx'),
    ]
    for (const source of modules) {
      expect(source).toContain('var(--av-')
      expect(source).not.toMatch(/bg-white|text-black|border-black|bg-gray-|text-gray-|border-gray-|#F8F9FA/)
    }
    expect(read('src/pages/Login.tsx')).toContain("surface: 'var(--av-surface-2)'")
  })

  it('keeps pricing, payment summary, webhooks and API key tools theme-consistent', () => {
    const modules = [
      read('src/pages/Pricing.tsx'),
      read('src/pages/Premium.tsx'),
      read('src/pages/Webhooks.tsx'),
      read('src/pages/APIKeys.tsx'),
    ]
    for (const source of modules) {
      expect(source).toContain('var(--av-')
      expect(source).not.toMatch(/bg-white|text-black|border-black|bg-gray-|text-gray-|border-gray-/)
    }
  })

  it('themes document-signing surfaces without changing signature ink or canvas', () => {
    const signing = read('src/pages/SignDocument.tsx')
    expect(signing).toContain('bg-[var(--av-surface-elevated)]')
    expect(signing).toContain('border-[var(--av-border)]')
    expect(signing).toContain('text-[var(--av-text)]')
    expect(signing).toContain("ctx.strokeStyle = '#202124'")
    expect(signing).toContain('w-full bg-white rounded-xl border-2 border-[var(--av-border)] touch-none cursor-crosshair')
  })


  it('keeps equipment and quality-control workspaces theme-safe and mobile-friendly', () => {
    const equipment = read('src/pages/Equipment.tsx')
    const lab = read('src/pages/LabQC.tsx')
    for (const source of [equipment, lab]) {
      expect(source).toContain('bg-[var(--av-surface-elevated)]')
      expect(source).toContain('border-[var(--av-border)]')
      expect(source).toContain('grid-cols-1 sm:grid-cols-3')
      expect(source).not.toMatch(/bg-white|text-black|border-black|bg-gray-|text-gray-|border-gray-/)
    }
  })


  it('keeps chat, tickets and the canonical acquisition page aligned with shared surfaces', () => {
    const modules = [
      read('src/pages/Chat.tsx'),
      read('src/pages/Tickets.tsx'),
      read('src/pages/LandingCanonical.tsx'),
    ]
    for (const source of modules) {
      expect(source).toContain('var(--av-')
      expect(source).not.toMatch(/bg-\\[#F8F9FA\\]|bg-white|text-black|border-black/)
    }
  })


  it('keeps public growth, comparison and industry pages on the shared Avenize palette', () => {
    const modules = [
      read('src/pages/GrowthTools.tsx'),
      read('src/pages/PublicAnswers.tsx'),
      read('src/pages/PublicCompare.tsx'),
      read('src/pages/GrowthResources.tsx'),
      read('src/pages/IndustryPage.tsx'),
      read('src/pages/LandingCanonical.tsx'),
    ]
    for (const source of modules) {
      expect(source).toContain('var(--av-')
      expect(source).not.toMatch(/bg-white|text-black|border-black/)
    }
  })

  it('keeps project-template cards and editors theme-consistent', () => {
    const templates = read('src/pages/ProjectTemplates.tsx')
    expect(templates).toContain('bg-[var(--av-surface-elevated)]')
    expect(templates).toContain('border-[var(--av-border)]')
    expect(templates).not.toMatch(/bg-white|border-black/)
  })


  it('keeps documents, audit, risk, OKR and owner intelligence views theme-safe', () => {
    const modules = [
      read('src/pages/OwnerInsights.tsx'),
      read('src/pages/DocumentsHub.tsx'),
      read('src/pages/SelfAudit.tsx'),
      read('src/pages/DataQuality.tsx'),
      read('src/pages/OKR.tsx'),
      read('src/pages/RiskRegister.tsx'),
      read('src/pages/TrustRecovery.tsx'),
      read('src/pages/OwnerIntelligence.tsx'),
      read('src/pages/MonthlyReview.tsx'),
    ]
    for (const source of modules) {
      expect(source).toContain('var(--av-')
      expect(source).not.toMatch(/bg-white|text-black|border-black|bg-gray-|text-gray-|border-gray-|#F8F9FA/)
    }
  })


  it('keeps data export, global search and services controls theme-aware', () => {
    const modules = [
      read('src/pages/DataExport.tsx'),
      read('src/pages/SearchPage.tsx'),
      read('src/pages/Services.tsx'),
    ]
    for (const source of modules) {
      expect(source).toContain('var(--av-')
      expect(source).not.toMatch(/bg-white|text-black|border-black|bg-gray-|text-gray-|border-gray-|#F8F9FA/)
    }
  })


  it('keeps shared error, onboarding, feedback and personalization surfaces theme-aware', () => {
    const modules = [
      read('src/components/ErrorBoundary.tsx'),
      read('src/components/PersonalizationHub.tsx'),
      read('src/components/RequireModule.tsx'),
      read('src/components/OnboardingGate.tsx'),
      read('src/components/BetaFeedbackButton.tsx'),
      read('src/components/QCDashboard.tsx'),
    ]
    for (const source of modules) {
      expect(source).toContain('var(--av-')
      expect(source).not.toMatch(/bg-white|text-black|border-black/)
    }
  })


  it('keeps meeting intelligence, reports and analytics on shared Avenize palette tokens', () => {
    const modules = [
      read('src/pages/MeetingIntelligenceView.tsx'),
      read('src/pages/MeetingReportView.tsx'),
      read('src/pages/MeetingAnalyticsView.tsx'),
    ]
    for (const source of modules) {
      expect(source).toContain('var(--av-')
      expect(source).not.toMatch(/#F8F9FA|#FFFFFF|#9AA0A6|#E8EAED/)
    }
  })

  it('keeps subsidiary, maintenance, procurement and property tables theme-aware', () => {
    const modules = [
      read('src/pages/Subsidiaries.tsx'),
      read('src/pages/MaintenanceRequests.tsx'),
      read('src/pages/PurchaseOrders.tsx'),
      read('src/pages/Vendors.tsx'),
      read('src/pages/LeaseManagement.tsx'),
      read('src/pages/PropertySales.tsx'),
    ]
    for (const source of modules) {
      expect(source).toContain('var(--av-')
      expect(source).not.toMatch(/bg-white|text-black|border-black|#F8F9FA/)
    }
  })


  it('keeps knowledge, property-owner and not-found routes on shared surface tokens', () => {
    const modules = [
      read('src/pages/Knowledge.tsx'),
      read('src/pages/PropertyOwners.tsx'),
      read('src/pages/NotFound.tsx'),
    ]
    for (const source of modules) {
      expect(source).toContain('var(--av-')
      expect(source).not.toMatch(/bg-white|text-black|border-black|#F8F9FA/)
    }
  })

  it('keeps meeting capture sidebar controls themed while retaining the dark video stage', () => {
    const capture = read('src/pages/MeetingCapture.tsx')
    expect(capture).toContain('bg-[var(--av-surface-elevated)]')
    expect(capture).toContain('bg-[var(--av-surface-2)] shadow-sm text-[var(--av-primary)]')
    expect(capture).toContain('bg-black col-span-2')
  })


  it('traps keyboard focus and restores page interaction in the mobile workspace drawer', () => {
    expect(shell).toContain('mobileMenuTriggerRef')
    expect(shell).toContain("event.key === 'Escape'")
    expect(shell).toContain("if (event.key !== 'Tab') return")
    expect(shell).toContain('const focusable = getFocusable()')
    expect(shell).toContain("!element.closest('[hidden]')")
    expect(shell).toContain('element.getClientRects().length > 0')
    expect(shell).toContain('last.focus()')
    expect(shell).toContain('first.focus()')
    expect(shell).toContain("document.body.style.overflow = 'hidden'")
    expect(shell).toContain('document.body.style.overflow = previousOverflow')
    expect(shell).toContain('mobileMenuTriggerRef.current?.focus()')
  })

})
