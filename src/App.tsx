import { AvenizeMark } from './components/AvenizeMark'
import { useState, useEffect, lazy, Suspense } from 'react'
import { Routes, Route, Navigate, useLocation, useSearchParams } from 'react-router-dom'
import { AuthProvider, useAuth } from './lib/AuthContext'
import { BusinessProvider, useBusiness } from './lib/BusinessContext'
import { ToastProvider } from './components/Toast'
import { AvenizeDialogProvider } from './components/AvenizeDialog'
import { GamificationProvider } from './lib/GamificationContext'
import { BrandingProvider } from './lib/BrandingContext'
import { LocaleProvider } from './lib/LocaleContext'
import Shell from './components/Shell'
import { RouteMeta } from './components/RouteMeta'
import BetaFeedbackButton from './components/BetaFeedbackButton'
import QCDashboard from './components/QCDashboard'
import PersonalizationHub from './components/PersonalizationHub'
import { setupGlobalErrorHandlers } from './lib/quality-control'
import { useGlobalCommands, useCommandPalette } from './components/CommandPalette'
import { useOnlineStatus } from './hooks/useOnlineStatus'
import { PageSkeleton } from './components/Skeleton'
import PlatformAdminMfaGate from './components/security/PlatformAdminMfaGate'
import RequireModule from './components/RequireModule'
import type { ModuleKey } from './lib/useModuleAccess'
import { getUserMfa, mfaRequired, isMfaVerified } from './lib/mfa'
import { KeyboardShortcutsModal } from './components/KeyboardShortcuts'
import OnboardingGate from './components/OnboardingGate'

// Initialize QC system on app load
setupGlobalErrorHandlers()

// Lazy load heavy pages for code splitting
const Login = lazy(() => import('./pages/Login'))
const Signup = lazy(() => import('./pages/Signup'))
const ForgotPassword = lazy(() => import('./pages/ForgotPassword'))
const UpdatePassword = lazy(() => import('./pages/UpdatePassword'))
const Onboarding = lazy(() => import('./pages/Onboarding'))
const Join = lazy(() => import('./pages/Join'))
const AuthCallback = lazy(() => import('./pages/AuthCallback'))
const Dashboard = lazy(() => import('./pages/Dashboard'))
const CRM = lazy(() => import('./pages/CRM'))
const HumanResources = lazy(() => import('./pages/HumanResources'))
const Operations = lazy(() => import('./pages/Operations'))
const SalesPerformance = lazy(() => import('./pages/SalesPerformance'))
const FinanceCenter = lazy(() => import('./pages/FinanceCenter'))
const Logistics = lazy(() => import('./pages/Logistics'))
const Equipment = lazy(() => import('./pages/Equipment'))
const LabQC = lazy(() => import('./pages/LabQC'))
const Payments = lazy(() => import('./pages/Payments'))
const Pricing = lazy(() => import('./pages/Pricing'))
const Reports = lazy(() => import('./pages/Reports'))
const Settings = lazy(() => import('./pages/Settings'))
const Profile = lazy(() => import('./pages/Profile'))
const WorkspaceSettings = lazy(() => import('./pages/WorkspaceSettings'))
const More = lazy(() => import('./pages/More'))
const Social = lazy(() => import('./pages/Social'))
const Approvals = lazy(() => import('./pages/Approvals'))
const Tasks = lazy(() => import('./pages/Tasks'))
const Merit = lazy(() => import('./pages/Merit'))
const CashFlow = lazy(() => import('./pages/CashFlow'))
const Chat = lazy(() => import('./pages/Chat'))
const Knowledge = lazy(() => import('./pages/Knowledge'))
const Automations = lazy(() => import('./pages/Automations'))
const Tickets = lazy(() => import('./pages/Tickets'))
const Campaigns = lazy(() => import('./pages/Campaigns'))
const Accounting = lazy(() => import('./pages/Accounting'))
const BrandingSettings = lazy(() => import('./pages/BrandingSettings'))
const SecuritySettings = lazy(() => import('./pages/SecuritySettings'))
const SSOSettings = lazy(() => import('./pages/SSOSettings'))
const LiveChat = lazy(() => import('./pages/LiveChat'))
const PublicAppointments = lazy(() => import('./pages/PublicAppointments'))
const APISettings = lazy(() => import('./pages/APISettings'))
const CustomerPortal = lazy(() => import('./pages/CustomerPortal'))
const ProjectSettings = lazy(() => import('./pages/ProjectSettings'))
const RoleSettings = lazy(() => import('./pages/RoleSettings'))
const Calendar = lazy(() => import('./pages/Calendar'))
const Requisitions = lazy(() => import('./pages/Requisitions'))
const TimeTracking = lazy(() => import('./pages/TimeTracking'))
const Events = lazy(() => import('./pages/Events'))
const Monitoring = lazy(() => import('./pages/Monitoring'))
const Organogram = lazy(() => import('./pages/Organogram'))
const LandingCanonical = lazy(() => import('./pages/LandingCanonical'))
const GrowthTools = lazy(() => import('./pages/GrowthTools'))
const PublicAnswers = lazy(() => import('./pages/PublicAnswers'))
const PublicCompare = lazy(() => import('./pages/PublicCompare'))
const GrowthCommandCenter = lazy(() => import('./pages/GrowthCommandCenter'))
const OrganicGrowthEngine = lazy(() => import('./pages/OrganicGrowthEngine'))
const GrowthResources = lazy(() => import('./pages/GrowthResources'))
const IndustryPage = lazy(() => import('./pages/IndustryPage'))
const CompanyHome = lazy(() => import('./pages/CompanyHome'))
const BusinessHome = lazy(() => import('./pages/BusinessHome'))
// AICapture is now surfaced inside Meetings only; /app/capture redirects to /app/meetings.
const AskAvenize = lazy(() => import('./pages/AskAvenize'))
const ObserverView = lazy(() => import('./pages/ObserverView'))
const Simulation = lazy(() => import('./pages/Simulation'))
const IntelligenceHub = lazy(() => import('./pages/IntelligenceHub'))
const OperationalIntelligenceDesks = lazy(() => import('./pages/OperationalIntelligenceDesks'))
const GovernanceHub = lazy(() => import('./pages/GovernanceHub'))
const MigrationPipeline = lazy(() => import('./pages/MigrationPipeline'))
const VendorPortal = lazy(() => import('./pages/VendorPortal'))
const ControlAuditHub = lazy(() => import('./pages/ControlAuditHub'))
const PersonaHub = lazy(() => import('./pages/PersonaHub'))
const ExecutiveCockpit = lazy(() => import('./pages/ExecutiveCockpit'))
const CompanyWall = lazy(() => import('./pages/CompanyWall'))
const MarketIndex = lazy(() => import('./pages/MarketIndex'))
const Legal = lazy(() => import('./pages/Legal'))
const Procurement = lazy(() => import('./pages/Procurement'))
const OrganizationalMemory = lazy(() => import('./pages/OrganizationalMemory'))
const RealityGap = lazy(() => import('./pages/RealityGap'))
const SelfAudit = lazy(() => import('./pages/SelfAudit'))
const DataQuality = lazy(() => import('./pages/DataQuality'))
const OKR = lazy(() => import('./pages/OKR'))
const RiskRegister = lazy(() => import('./pages/RiskRegister'))
const TrustRecovery = lazy(() => import('./pages/TrustRecovery'))
const OwnerIntelligence = lazy(() => import('./pages/OwnerIntelligence'))
const DiscoveryIntelligence = lazy(() => import('./pages/DiscoveryIntelligence'))
const BuilderDashboard = lazy(() => import('./pages/BuilderDashboard'))
const PlatformOpsDashboard = lazy(() => import('./pages/PlatformOpsDashboard'))
const RiverwaysAdmin = lazy(() => import('./pages/RiverwaysAdmin'))
const MonthlyReview = lazy(() => import('./pages/MonthlyReview'))
const Meetings = lazy(() => import('./pages/Meetings'))
const MeetingCapture = lazy(() => import('./pages/MeetingCapture'))
const MeetingIntelligenceView = lazy(() => import('./pages/MeetingIntelligenceView'))
const MeetingReportView = lazy(() => import('./pages/MeetingReportView'))
const MeetingAnalyticsView = lazy(() => import('./pages/MeetingAnalyticsView'))
const ProjectsNigeria = lazy(() => import('./pages/ProjectsNigeria'))
const ProjectTemplates = lazy(() => import('./pages/ProjectTemplates'))
const InventoryNigeria = lazy(() => import('./pages/InventoryNigeria'))
const FinanceNigeria = lazy(() => import('./pages/FinanceNigeria'))
const Quotes = lazy(() => import('./pages/Quotes'))
const OwnerInsights = lazy(() => import('./pages/OwnerInsights'))
const LeaseManagement = lazy(() => import('./pages/LeaseManagement'))
const MaintenanceRequests = lazy(() => import('./pages/MaintenanceRequests'))
const ElectronicSignatures = lazy(() => import('./pages/ElectronicSignatures'))
const SignDocument = lazy(() => import('./pages/SignDocument'))
const DocumentsHub = lazy(() => import('./pages/DocumentsHub'))
const FieldLocation = lazy(() => import('./pages/FieldLocation'))
const LeadCapture = lazy(() => import('./pages/LeadCapture'))
const Requests = lazy(() => import('./pages/Requests'))
const SalesOrders = lazy(() => import('./pages/SalesOrders'))
const QuotePortal = lazy(() => import('./pages/QuotePortal'))
const Leads = lazy(() => import('./pages/Leads'))
const Recruitment = lazy(() => import('./pages/Recruitment'))
const People = lazy(() => import('./pages/People'))
const Webhooks = lazy(() => import('./pages/Webhooks'))
const Appraisals = lazy(() => import('./pages/Appraisals'))
const Payroll = lazy(() => import('./pages/Payroll'))
const APIKeys = lazy(() => import('./pages/APIKeys'))
const Properties = lazy(() => import('./pages/Properties'))
const PropertyOwners = lazy(() => import('./pages/PropertyOwners'))
const PropertySales = lazy(() => import('./pages/PropertySales'))

const Premium = lazy(() => import('./pages/Premium'))
const StaffProfile = lazy(() => import('./pages/StaffProfile'))
const BusinessInfrastructure = lazy(() => import('./pages/BusinessInfrastructure'))
const AdminAnalytics = lazy(() => import('./pages/AdminAnalytics'))
const ErrorBoundary = lazy(() => import('./components/ErrorBoundary'))
const CookieConsent = lazy(() => import('./components/CookieConsent'))
const NotFound = lazy(() => import('./pages/NotFound'))
const Privacy = lazy(() => import('./pages/Privacy'))
const Notifications = lazy(() => import('./pages/Notifications'))
const Terms = lazy(() => import('./pages/Terms'))
const Contact = lazy(() => import('./pages/Contact'))
const CookiePolicy = lazy(() => import('./pages/CookiePolicy'))
const HelpCenter = lazy(() => import('./pages/HelpCenter'))
const AuditLog = lazy(() => import('./pages/AuditLog'))
const DataExport = lazy(() => import('./pages/DataExport'))
const SearchPage = lazy(() => import('./pages/SearchPage'))

const CommentsPage = lazy(() => import('./pages/CommentsAndTimeline').then(m => ({ default: m.CommentsPage })))
const CurrencyExchange = lazy(() => import('./pages/CurrencyExchange'))
const WorkflowBuilder = lazy(() => import('./pages/WorkflowBuilder'))
const Organization = lazy(() => import('./pages/Organization'))
const Subsidiaries = lazy(() => import('./pages/Subsidiaries'))

const LeaveManagement = lazy(() => import('./pages/LeaveManagement'))
const Announcements = lazy(() => import('./pages/Announcements'))
const ExpenseClaims = lazy(() => import('./pages/ExpenseClaims'))
const Receipts = lazy(() => import('./pages/Receipts'))
const AssetManagement = lazy(() => import('./pages/AssetManagement'))
const ResourceBooking = lazy(() => import('./pages/ResourceBooking'))
const Services = lazy(() => import('./pages/Services'))
const PurchaseOrders = lazy(() => import('./pages/PurchaseOrders'))
const Vendors = lazy(() => import('./pages/Vendors'))
const Attendance = lazy(() => import('./pages/Attendance'))
const PaymentSettings = lazy(() => import('./pages/PaymentSettings'))
const NotificationsCenter = lazy(() => import('./pages/NotificationsCenter'))
const Departments = lazy(() => import('./pages/Departments'))
const Subscription = lazy(() => import('./pages/Subscription'))
const Budgets = lazy(() => import('./pages/Budgets'))

// Loading fallback component
function PageLoader() {
  return (
    <div className="min-h-screen p-6 bg-[#F8F9FA]">
      <PageSkeleton />
    </div>
  )
}

// MFA gate: once a session + staff record exist, verify the user has cleared
// their second factor (if they have TOTP enabled) before rendering the app.
// This closes the bypass where a user with an existing session cookie could
// type an /app URL and skip the login-page MFA challenge.
function MfaGate({ children }: { children: React.ReactNode }) {
  const { session } = useAuth()
  const location = useLocation()
  const [checking, setChecking] = useState(true)
  const [blocked, setBlocked] = useState(false)
  const [checkError, setCheckError] = useState(false)
  const [retry, setRetry] = useState(0)

  useEffect(() => {
    let cancelled = false
    const check = async () => {
      setChecking(true)
      setCheckError(false)

      // Privileged dashboards use the server-enforced native Supabase MFA
      // gate below. Do not use the legacy client-only TOTP marker here.
      const privilegedRoute = ['/builder', '/platform-ops', '/riverways-admin'].includes(location.pathname)
      if (privilegedRoute) {
        if (!cancelled) { setChecking(false); setBlocked(false) }
        return
      }

      if (!session?.user?.id) {
        if (!cancelled) setChecking(false)
        return
      }
      // Legacy user MFA remains a client-side compatibility layer for
      // ordinary workspaces. Platform administrators are protected by AAL2.
      if (isMfaVerified(session.user.id)) {
        if (!cancelled) { setChecking(false); setBlocked(false) }
        return
      }

      try {
        const mfa = await getUserMfa(session)
        if (cancelled) return
        if (mfaRequired(mfa)) setBlocked(true)
        setChecking(false)
      } catch {
        // A failed security lookup must never be interpreted as "MFA off".
        if (!cancelled) {
          setBlocked(true)
          setCheckError(true)
          setChecking(false)
        }
      }
    }
    void check()
    return () => { cancelled = true }
  }, [session, location.pathname, retry])

  if (checking) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-white">
        <div className="w-8 h-8 border-2 border-black border-t-blue-600 rounded-full animate-spin" />
      </div>
    )
  }
  if (checkError) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-white px-4">
        <div className="max-w-md text-center">
          <p className="font-semibold text-slate-900">Security verification is unavailable</p>
          <p className="mt-2 text-sm text-slate-600">Avenize cannot verify your MFA settings. Access is paused until the check succeeds.</p>
          <button type="button" onClick={() => setRetry(value => value + 1)} className="mt-4 rounded-lg bg-blue-600 px-4 py-2 text-sm font-semibold text-white">Retry security check</button>
        </div>
      </div>
    )
  }
  if (blocked) {
    return <Navigate to="/login?mfa=1" replace />
  }
  return <>{children}</>
}

// Shared auth screens for the route guards. Kept deliberately small and
// token-free (they render before the app shell exists).
function AuthLoadingScreen({ stuck, onRetry }: { stuck: boolean; onRetry: () => void }) {
  if (stuck) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-white">
        <div className="flex flex-col items-center gap-4 text-center px-4">
          <AvenizeMark size={48} aria-label="Avenize" className="text-[var(--av-primary)]" />
          <p className="text-[var(--av-text)] font-medium">Taking a moment to load your workspace…</p>
          <p className="text-sm text-[var(--av-text-muted)]">This usually finishes in a second. If it doesn't, check your connection and retry.</p>
          <button
            onClick={onRetry}
            className="px-5 py-2 rounded-lg bg-[var(--av-primary)] text-white text-sm hover:bg-[var(--av-primary-hover)]"
          >
            Retry
          </button>
        </div>
      </div>
    )
  }
  return (
    <div className="min-h-screen flex items-center justify-center bg-white">
      <div className="flex flex-col items-center gap-4">
        <AvenizeMark size={48} aria-label="Avenize" className="text-[var(--av-primary)]" />
        <div className="w-8 h-8 border-2 border-[var(--av-border)] border-t-[var(--av-primary)] rounded-full animate-spin" />
      </div>
    </div>
  )
}

function RequireAuth({ children }: { children: React.ReactNode }) {
  const { membership, refreshStaff, signOut } = useAuth()
  const [stuck, setStuck] = useState(false)
  const location = useLocation()

  // Safety net: membership should resolve or error out; if a request hangs
  // forever (network stall), stop spinning and offer a retry.
  useEffect(() => {
    if (membership === 'loading') {
      setStuck(false)
      const t = setTimeout(() => setStuck(true), 6000)
      return () => clearTimeout(t)
    }
    setStuck(false)
  }, [membership])

  if (membership === 'loading') {
    return <AuthLoadingScreen stuck={stuck} onRetry={() => { setStuck(false); void refreshStaff() }} />
  }

  // No session - redirect to login. Preserve the page the user was trying to
  // reach (only for in-app routes) so re-login returns them there instead of
  // always dropping them on the dashboard.
  if (membership === 'anonymous') {
    const inApp = location.pathname.startsWith('/app/')
    const dest = inApp ? `/login?redirect=${encodeURIComponent(location.pathname + location.search)}` : '/login'
    return <Navigate to={dest} replace />
  }

  // The membership lookup itself failed (DB/RLS/network). This is NOT a
  // sign-out and NOT a new user — the session stays intact and the user can
  // retry in place.
  if (membership === 'error') {
    return <AuthLoadingScreen stuck onRetry={() => void refreshStaff()} />
  }

  // The member record exists but was deactivated by the business.
  if (membership === 'deactivated') {
    return (
      <div className="min-h-screen flex items-center justify-center bg-white">
        <div className="flex flex-col items-center gap-4 text-center px-4 max-w-sm">
          <AvenizeMark size={48} aria-label="Avenize" className="text-[var(--av-primary)]" />
          <p className="text-[var(--av-text)] font-medium">Your access to this workspace was deactivated</p>
          <p className="text-sm text-[var(--av-text-muted)]">Contact your business owner or admin if you think this is a mistake.</p>
          <button
            onClick={() => void signOut()}
            className="px-5 py-2 rounded-lg bg-[var(--av-primary)] text-white text-sm hover:bg-[var(--av-primary-hover)]"
          >
            Sign out
          </button>
        </div>
      </div>
    )
  }

  // A genuinely new authenticated user with no staff record — onboarding.
  // (business_id presence is the authoritative membership signal; we
  // deliberately do NOT gate on the legacy onboarding_completed flag, which is
  // stale on live databases and previously caused an /app <-> /onboarding
  // redirect loop.)
  if (membership === 'onboarding_required') {
    return <Navigate to="/onboarding" replace />
  }

  // member: fully authenticated and belongs to an organization - verify
  // MFA then show app
  return (
    <MfaGate>
      <BetaFeedbackButton />
      {children}
    </MfaGate>
  )
}

// Module gate helper: wraps a route element in <RequireModule> so the
// server-side can_access_module check is enforced at the route layer, not
// just in the sidebar. A user can't reach a gated module by typing the URL.
// Every page gets its own boundary so one rendering failure does not replace
// the entire routed application. Supply the active tenant to crash reporting,
// but keep the boundary itself outside the business page's render tree.
function RouteErrorBoundary({ children }: { children: React.ReactNode }) {
  const { activeBusinessId } = useBusiness()
  const { staff } = useAuth()
  const businessId = activeBusinessId ?? staff?.business_id ?? undefined
  return <ErrorBoundary key={businessId ?? 'no-business'} businessId={businessId}>{children}</ErrorBoundary>
}

function guarded(el: React.ReactElement) {
  return <RouteErrorBoundary>{el}</RouteErrorBoundary>
}

function mg(module: ModuleKey, el: React.ReactElement) {
  return guarded(<RequireModule module={module}>{el}</RequireModule>)
}

function PaymentReturnLanding() {
  const [params] = useSearchParams()
  const reference = params.get('reference') || params.get('trxref')
  if (!reference) return <LandingCanonical />
  const provider = params.get('provider') === 'paddle' ? 'paddle' : 'paystack'
  const nativeReturn = params.get('nativeReturn') === '1' ? '&nativeReturn=1' : ''
  return <Navigate to={`/app/subscription?reference=${encodeURIComponent(reference)}&provider=${provider}${nativeReturn}`} replace />
}

function AppRoutes() {
  // Backward-compatible redirects: old flat paths → new /app/... paths
  const appRoutes = [
    'dashboard', 'crm', 'projects', 'finance', 'quotes', 'payments', 'hr',
    'inventory', 'reports', 'settings', 'more', 'social', 'approvals', 'tasks',
    'merit', 'cashflow', 'chat', 'knowledge', 'automations', 'tickets',
    'campaigns', 'accounting', 'branding', 'security', 'sso', 'api', 'portal',
    'calendar', 'requisitions', 'time', 'events', 'monitoring', 'organogram',
    'meetings'
  ]

  return (
    <ErrorBoundary>
      <RouteMeta />
      <Suspense fallback={<PageLoader />}>
        <Routes>
        <Route path="/" element={guarded(<PaymentReturnLanding />)} />
        <Route path="/growth" element={guarded(<GrowthTools />)} />
        <Route path="/answers" element={guarded(<PublicAnswers />)} />
        <Route path="/answers/:slug" element={guarded(<PublicAnswers />)} />
        <Route path="/compare" element={guarded(<PublicCompare />)} />
        <Route path="/compare/:slug" element={guarded(<PublicCompare />)} />
        <Route path="/resources" element={guarded(<GrowthResources />)} />
        <Route path="/industry/:slug" element={guarded(<IndustryPage />)} />
        {/* /v1 was a second marketing homepage with its own dark navbar
            (bg-[#111111]/90, 43 untokenized white/black classes) served from a
            separate 1214-line module. Nothing links to it and it is absent from
            the sitemap, so it is retired to the canonical homepage rather than
            kept as a competing visual philosophy a future reader must maintain. */}
        <Route path="/v1" element={<Navigate to="/" replace />} />
        {/* Legacy flat paths that predate the /app namespace. Without these they
            fall through to NotFound; redirect instead so old links and bookmarks
            never dead-end. */}
        <Route path="/chat" element={<Navigate to="/app/chat" replace />} />
        <Route path="/crm" element={<Navigate to="/app/crm" replace />} />
        <Route path="/tasks" element={<Navigate to="/app/tasks" replace />} />
        <Route path="/settings" element={<Navigate to="/app/settings" replace />} />
        <Route path="/settings/*" element={<Navigate to="/app/settings" replace />} />
        <Route path="/login" element={guarded(<Login />)} />
        <Route path="/signup" element={guarded(<Signup />)} />
        <Route path="/forgot-password" element={guarded(<ForgotPassword />)} />
        <Route path="/update-password" element={guarded(<UpdatePassword />)} />
        <Route path="/onboarding" element={guarded(<OnboardingGate><Onboarding /></OnboardingGate>)} />
        <Route path="/join/:inviteId" element={guarded(<Join />)} />
        <Route path="/pricing" element={guarded(<Pricing />)} />
        <Route path="/auth/callback" element={guarded(<AuthCallback />)} />
        <Route path="/upgrade" element={guarded(<Premium />)} />
        <Route path="/owner-insights" element={guarded(<OwnerInsights />)} />
        <Route path="/field-location" element={guarded(<FieldLocation />)} />
        <Route path="/lead/:source?" element={guarded(<LeadCapture />)} />
        <Route path="/leads" element={guarded(<LeadCapture />)} />
        <Route path="/book" element={guarded(<PublicAppointments />)} />
        <Route path="/book/:slug" element={guarded(<PublicAppointments />)} />
        <Route path="/sign/:token" element={guarded(<SignDocument />)} />
        {/* Public customer quote portal — the access token IS the authorization */}
        <Route path="/quote/:token" element={guarded(<QuotePortal />)} />
        {/* Builder/board dashboard — platform-operator surface (#19/#34).
            Gated by the builder_dashboard RPC (platform_admins allowlist), NOT
            a business role. Requires a session to call the RPC. */}
        <Route path="/builder" element={guarded(<RequireAuth><PlatformAdminMfaGate scope="platform"><BuilderDashboard /></PlatformAdminMfaGate></RequireAuth>)} />
        {/* Riverwayse platform operations dashboard — separate system from
            Owner Intelligence. "Is the platform working, right now, for
            everyone." Gated by is_platform_admin() (same allowlist as
            /builder). Not a business-owner surface. */}
        <Route path="/platform-ops" element={guarded(<RequireAuth><PlatformAdminMfaGate scope="platform"><PlatformOpsDashboard /></PlatformAdminMfaGate></RequireAuth>)} />
        {/* Riverways platform command center — backend gate
            (is_riverways_admin()) is the final authority. */}
        <Route path="/riverways-admin" element={guarded(<RequireAuth><PlatformAdminMfaGate scope="riverways"><RiverwaysAdmin /></PlatformAdminMfaGate></RequireAuth>)} />
        {/* System Governance is reachable ONLY through the Riverways Admin
            Control Plane (section=governance). The old standalone path is a
            nested redirect so any bookmarked link lands inside the admin
            surface, not on the raw governance panel. */}
        <Route
          path="/avenize/governance"
          element={
            <Navigate to="/riverways-admin?section=governance" replace />
          }
        />
        <Route path="/knowledge" element={guarded(<HelpCenter />)} />
        <Route path="/privacy" element={guarded(<Privacy />)} />
        <Route path="/terms" element={guarded(<Terms />)} />
        <Route path="/contact" element={guarded(<Contact />)} />
        <Route path="/cookies" element={guarded(<CookiePolicy />)} />
        {/* Backward-compatible redirects for old flat paths → /app/... */}
        {appRoutes.map(route => (
          <Route key={route} path={route} element={<Navigate to={`/app/${route}`} replace />} />
        ))}
        <Route path="settings/profile" element={<Navigate to="/app/settings/profile" replace />} />
        <Route path="*" element={guarded(<NotFound />)} />
        <Route
          path="/app"
          element={guarded(
            <RequireAuth>
              <Shell />
            </RequireAuth>
          )}
        >
        <Route index element={guarded(<BusinessHome />)} />
        {/* Culture hub preserved — no longer the primary home, but reachable */}
        <Route path="community" element={guarded(<CompanyHome />)} />
        <Route path="crm" element={mg('crm', <CRM />)} />
        <Route path="leads" element={mg('crm', <Leads />)} />
        <Route path="requests" element={mg('crm', <Requests />)} />
        <Route path="orders" element={mg('crm', <SalesOrders />)} />
        <Route path="projects/templates" element={mg('projects', <ProjectTemplates />)} />
        <Route path="projects" element={mg('projects', <ProjectsNigeria />)} />
        <Route path="finance" element={mg('finance', <FinanceCenter />)} />
        <Route path="quotes" element={mg('crm', <Quotes />)} />
        <Route path="payments" element={mg('finance', <Payments />)} />
        <Route path="hr" element={mg('hr', <HumanResources />)} />
        <Route path="people" element={mg('hr', <People />)} />
        {/* Aliases for paths referenced elsewhere (CommandPalette, CompanyHome,
            Shell) that had no route and 404'd. */}
        <Route path="dashboard" element={<Navigate to="/app" replace />} />
        <Route path="profile" element={<Navigate to="/app/settings/profile" replace />} />
        <Route path="staff" element={<Navigate to="/app/people" replace />} />
        <Route path="awards" element={<Navigate to="/app/wall?tab=recognition" replace />} />
        <Route path="kudos" element={<Navigate to="/app/wall?tab=recognition" replace />} />
        <Route path="polls" element={<Navigate to="/app/wall?tab=polls" replace />} />
        {/* Nested-path aliases: callers used a deeper path than the route. */}
        <Route path="finance/invoices" element={<Navigate to="/app/finance" replace />} />
        <Route path="settings/subscription" element={<Navigate to="/app/subscription" replace />} />
        <Route path="recruitment" element={mg('hr', <Recruitment />)} />
        <Route path="appraisals" element={mg('hr', <Appraisals />)} />
        <Route path="payroll" element={mg('finance', <Payroll />)} />
        <Route path="operations" element={mg('projects', <Operations />)} />
        <Route path="sales-performance" element={mg('crm', <SalesPerformance />)} />
        <Route path="logistics" element={mg('inventory', <Logistics />)} />
        <Route path="equipment" element={mg('inventory', <Equipment />)} />
        <Route path="lab" element={mg('inventory', <LabQC />)} />
        <Route path="inventory" element={mg('inventory', <InventoryNigeria />)} />
        <Route path="reports" element={mg('reports', <Reports />)} />
        <Route path="settings" element={guarded(<Settings />)} />
        <Route path="settings/projects" element={guarded(<ProjectSettings />)} />
        <Route path="settings/roles" element={guarded(<RoleSettings />)} />
        <Route path="settings/profile" element={guarded(<Profile />)} />
        <Route path="settings/workspace" element={guarded(<WorkspaceSettings />)} />
        <Route path="settings/payments" element={guarded(<PaymentSettings />)} />
        <Route path="settings/webhooks" element={guarded(<Webhooks />)} />
        <Route path="settings/api-keys" element={mg('api', <APIKeys />)} />
        <Route path="properties" element={mg('crm', <Properties />)} />
        <Route path="property-owners" element={mg('crm', <PropertyOwners />)} />
        <Route path="property-sales" element={mg('crm', <PropertySales />)} />
        <Route path="leases" element={mg('crm', <LeaseManagement />)} />
        <Route path="maintenance" element={mg('inventory', <MaintenanceRequests />)} />
        <Route path="signatures" element={mg('legal', <ElectronicSignatures />)} />
        <Route path="documents" element={mg('knowledge', <DocumentsHub />)} />
        <Route path="budgets" element={mg('finance', <Budgets />)} />
        <Route path="subscription" element={guarded(<Subscription />)} />
        <Route path="premium" element={guarded(<Premium />)} />
        <Route path="staff/:staffId" element={mg('hr', <StaffProfile />)} />
        <Route path="infrastructure" element={mg('inventory', <BusinessInfrastructure />)} />
        <Route path="home" element={guarded(<Dashboard />)} />
        <Route path="capture" element={<Navigate to="/app/meetings" replace />} />
        <Route path="ask" element={guarded(<AskAvenize />)} />
        <Route path="observer" element={guarded(<ObserverView />)} />
        <Route path="activity" element={guarded(<ObserverView />)} />
        <Route path="simulation" element={mg('intelligence', <Simulation />)} />
        <Route path="scenarios" element={mg('intelligence', <Simulation />)} />
        <Route path="intelligence" element={mg('intelligence', <IntelligenceHub />)} />
        <Route path="intelligence/desks" element={mg('intelligence', <OperationalIntelligenceDesks />)} />
        <Route path="governance" element={mg('self_audit', <GovernanceHub />)} />
        <Route path="migration" element={mg('inventory', <MigrationPipeline />)} />
        <Route path="vendor-portal" element={mg('procurement', <VendorPortal />)} />
        <Route path="control" element={mg('self_audit', <ControlAuditHub />)} />
        <Route path="personas" element={mg('hr', <PersonaHub />)} />
        <Route path="cockpit" element={mg('cockpit', <ExecutiveCockpit />)} />
        <Route path="executive" element={mg('cockpit', <ExecutiveCockpit />)} />
        <Route path="wall" element={mg('wall', <CompanyWall />)} />
        <Route path="market" element={mg('market', <MarketIndex />)} />
        <Route path="legal" element={mg('legal', <Legal />)} />
        <Route path="procurement" element={mg('procurement', <Procurement />)} />
        <Route path="rfqs" element={mg('procurement', <Procurement />)} />
        <Route path="memory" element={mg('memory', <OrganizationalMemory />)} />
        <Route path="reality-gap" element={mg('reality_gap', <RealityGap />)} />
        <Route path="self-audit" element={mg('self_audit', <SelfAudit />)} />
        <Route path="data-quality" element={mg('self_audit', <DataQuality />)} />
        <Route path="okrs" element={mg('hr', <OKR />)} />
        <Route path="risks" element={mg('self_audit', <RiskRegister />)} />
        <Route path="trust" element={mg('self_audit', <TrustRecovery />)} />
        <Route path="owner-intelligence" element={mg('self_audit', <OwnerIntelligence />)} />
        <Route path="discovery" element={mg('discovery', <DiscoveryIntelligence />)} />
        <Route path="growth-center" element={guarded(<GrowthCommandCenter />)} />
        <Route path="growth-engine" element={guarded(<OrganicGrowthEngine />)} />
        <Route path="review" element={mg('self_audit', <MonthlyReview />)} />
        <Route path="more" element={guarded(<More />)} />
        <Route path="social" element={mg('crm', <Social />)} />
        <Route path="approvals" element={mg('approvals', <Approvals />)} />
        <Route path="tasks" element={mg('tasks', <Tasks />)} />
        <Route path="merit" element={mg('hr', <Merit />)} />
        <Route path="cashflow" element={mg('finance', <CashFlow />)} />
        <Route path="chat" element={mg('chat', <Chat />)} />
        <Route path="knowledge" element={mg('knowledge', <Knowledge />)} />
        <Route path="automations" element={mg('automations', <Automations />)} />
        <Route path="tickets" element={mg('tasks', <Tickets />)} />
        <Route path="campaigns" element={mg('crm', <Campaigns />)} />
        <Route path="accounting" element={mg('finance', <Accounting />)} />
        <Route path="branding" element={guarded(<BrandingSettings />)} />
        <Route path="security" element={mg('security', <SecuritySettings />)} />
        <Route path="sso" element={mg('sso', <SSOSettings />)} />
        <Route path="live-chat" element={mg('chat', <LiveChat />)} />
        <Route path="invoices" element={mg('finance', <FinanceNigeria />)} />
        <Route path="e-invoicing" element={<Navigate to="/app/finance" replace />} />
        <Route path="api" element={mg('api', <APISettings />)} />
        <Route path="portal" element={guarded(<CustomerPortal />)} />
        <Route path="calendar" element={guarded(<Calendar />)} />
        <Route path="requisitions" element={guarded(<Requisitions />)} />
        <Route path="time" element={guarded(<TimeTracking />)} />
        <Route path="events" element={guarded(<Events />)} />
        <Route path="monitoring" element={guarded(<Monitoring />)} />
        <Route path="organogram" element={guarded(<Organogram />)} />
          <Route path="departments" element={guarded(<Departments />)} />
        <Route path="meetings" element={guarded(<Meetings />)} />
        <Route path="meeting-capture" element={guarded(<MeetingCapture />)} />
        <Route path="meetings/:meetingId/intelligence" element={guarded(<MeetingIntelligenceView />)} />
        <Route path="meetings/:meetingId/report" element={guarded(<MeetingReportView />)} />
        <Route path="meeting-analytics" element={guarded(<MeetingAnalyticsView />)} />
        <Route path="meetings-new" element={<Navigate to="/app/meetings" replace />} />
        <Route path="notifications" element={guarded(<Notifications />)} />
        <Route path="admin-analytics" element={guarded(<AdminAnalytics />)} />
        <Route path="audit-log" element={guarded(<AuditLog />)} />
        <Route path="export" element={guarded(<DataExport />)} />
        <Route path="search" element={guarded(<SearchPage />)} />
        <Route path="comments" element={guarded(<CommentsPage />)} />
        <Route path="currency" element={guarded(<CurrencyExchange />)} />
        <Route path="workflows" element={guarded(<WorkflowBuilder />)} />
        <Route path="organization" element={guarded(<Organization />)} />
        <Route path="subsidiaries" element={guarded(<Subsidiaries />)} />
        {/* The Board is organization structure, not a module — the old
            standalone page now lives in Organization → Governance. */}
        <Route path="board" element={<Navigate to="/app/organization?tab=governance" replace />} />
        <Route path="leave" element={guarded(<LeaveManagement />)} />
        <Route path="announcements" element={guarded(<Announcements />)} />
        <Route path="expenses" element={guarded(<ExpenseClaims />)} />
        <Route path="receipts" element={guarded(<Receipts />)} />
        <Route path="assets" element={guarded(<AssetManagement />)} />
        <Route path="booking" element={guarded(<ResourceBooking />)} />
        <Route path="services" element={guarded(<Services />)} />
        <Route path="purchase-orders" element={guarded(<PurchaseOrders />)} />
        <Route path="vendors" element={guarded(<Vendors />)} />
        <Route path="attendance" element={guarded(<Attendance />)} />
        <Route path="notifications-center" element={guarded(<NotificationsCenter />)} />
        </Route>
        </Routes>
      </Suspense>
    </ErrorBoundary>
  )
}

// Wrapper component that uses hooks requiring provider context
function AppShell() {
  const globalCommands = useGlobalCommands()
  const { CommandPaletteComponent } = useCommandPalette(globalCommands)
  const { isOffline } = useOnlineStatus()
  const [showShortcuts, setShowShortcuts] = useState(false)

  // Global keyboard shortcut to show shortcuts modal
  useEffect(() => {
    const handleKeyDown = (e: KeyboardEvent) => {
      // Cmd + / to show shortcuts
      if ((e.metaKey || e.ctrlKey) && e.key === '/') {
        e.preventDefault()
        setShowShortcuts(true)
      }
    }
    document.addEventListener('keydown', handleKeyDown)
    return () => document.removeEventListener('keydown', handleKeyDown)
  }, [])

  return (
    <ToastProvider>
      <GamificationProvider>
        <BrandingProvider>
          <LocaleProvider>
            <AvenizeDialogProvider>
            <CookieConsent />
            <AppRoutes />
            {/* Command Palette - Like Slack/Notion Cmd+K */}
            <CommandPaletteComponent />
            {/* Keyboard Shortcuts Modal */}
            <KeyboardShortcutsModal
              isOpen={showShortcuts}
              onClose={() => setShowShortcuts(false)}
            />
            {/* Offline indicator banner */}
            {isOffline && (
              <div className="fixed bottom-4 left-4 right-4 md:left-auto md:right-4 md:w-80 z-50 px-4 py-3 bg-amber-500 text-white rounded-xl shadow-lg flex items-center gap-3">
                <svg className="w-5 h-5 flex-shrink-0" fill="none" viewBox="0 0 24 24" stroke="currentColor">
                  <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M18.364 5.636a9 9 0 010 12.728m0 0l-2.829-2.829m2.829 2.829L21 21M15.536 8.464a5 5 0 010 7.072m0 0l-2.829-2.829m-4.243 2.829a4.978 4.978 0 01-1.414-2.83m-1.414 5.658a9 9 0 01-2.167-9.238m7.824 2.167a1 1 0 111.414 1.414m-1.414-1.414L3 3m8.293 8.293l1.414 1.414" />
                </svg>
                <div>
                  <p className="font-medium text-sm">You're offline</p>
                  <p className="text-xs opacity-90">Changes will sync when you're back online</p>
                </div>
              </div>
            )}
            {/* Quality Control Dashboard - visible in dev mode */}
            {import.meta.env.DEV && <QCDashboard />}
            {/* Personalization Hub - suggestions based on user behavior */}
            <PersonalizationHub />
            </AvenizeDialogProvider>
          </LocaleProvider>
        </BrandingProvider>
      </GamificationProvider>
    </ToastProvider>
  )
}

export default function App() {
  return (
    <AuthProvider>
      <BusinessProvider>
        <AppShell />
      </BusinessProvider>
    </AuthProvider>
  )
}
// force redeploy Sun Aug  9 00:01:15 UTC 2026
// deploy-1786234570-dxvwho2g