import { Avatar } from './ImageComponents'
import { NavLink, Outlet, useLocation, useNavigate } from 'react-router-dom'
import { useEffect, useMemo, useRef, useState } from 'react'
import {
  Home, Users2, FolderKanban, Wallet, Contact, Boxes, BarChart3, Settings as SettingsIcon,
  LayoutGrid, Search, Share2, CheckSquare, Book, Headphones,
  Calendar as CalendarIcon, Clock, FileText, Activity, Network, Palette,
  Crown, MessageSquare as ChatIcon, Building2, Target, UserPlus, Briefcase, Award,
  Receipt, ScanLine, Building, HeadphonesIcon, FileText as FileTextIcon,
  Landmark,
  Shield, Tag, TrendingUp, Truck, ClipboardList, PackageOpen, Sparkles, FlaskConical, Brain,
  ShieldCheck, ChevronDown, LogOut, Calculator, DollarSign, ShieldAlert,
  Wrench, CreditCard, Bell, Megaphone, LifeBuoy, Settings2,
  Scale, ShoppingCart, BookOpen, Globe, Stethoscope, GitCompare, Video, ArrowLeftRight,
  PanelLeftClose, PanelLeftOpen, Menu,
} from 'lucide-react'
import { useAuth } from '../lib/AuthContext'
import { useLocale } from '../lib/LocaleContext'
import { useBranding } from '../lib/BrandingContext'
import { useAccessibleModules, type ModuleKey } from '../lib/useModuleAccess'
import { deriveFunction, type BusinessFunction } from '../lib/functionHome'
import { useExperienceContext } from '../lib/useExperienceContext'
import { useWorkspaceSelection } from '../lib/useWorkspaceSelection'
import { useUsageTracking } from '../lib/useUsageTracking'
import { useBusinessPulse } from '../lib/useBusinessPulse'
import { useDbState } from '../lib/useDbState'
import { mountAvenizeLiquidMark } from './AvenizeLiquidMark'
import NotificationBell from './NotificationBell'
import { SubsidiarySwitcher } from './SubsidiarySwitcher'
import ToolOnboardingPopup from './ToolOnboardingPopup'
import { RoleSwitcher } from './RoleSwitcher'

const TOOL_KEY_MAP: Record<string, string> = {
  '/app': 'dashboard',
  '/app/capture': 'dashboard',
  '/app/chat': 'chat',
  '/app/tasks': 'tasks',
  '/app/calendar': 'calendar',
  '/app/time': 'time-tracking',
  '/app/crm': 'crm',
  '/app/projects': 'projects',
  '/app/finance': 'finance',
  '/app/hr': 'people',
  '/app/inventory': 'inventory',
  '/app/settings': 'settings',
}

type NavItem = { to: string; label: string; icon: typeof Home; toolKey?: string; end?: boolean; ownerOnly?: boolean }
type NavGroup = { id: string; label: string; icon: typeof Home; items: NavItem[]; defaultOpen?: boolean }

const ROUTE_MODULE: Record<string, ModuleKey> = {
  '/app/cockpit': 'cockpit', '/app/executive': 'cockpit',
  '/app/intelligence': 'intelligence', '/app/scenarios': 'intelligence',
  '/app/simulation': 'intelligence', '/app/market': 'market',
  '/app/wall': 'wall', '/app/legal': 'legal', '/app/procurement': 'procurement',
  '/app/rfqs': 'procurement', '/app/vendor-portal': 'procurement',
  '/app/memory': 'memory', '/app/reality-gap': 'reality_gap',
  '/app/self-audit': 'self_audit', '/app/governance': 'self_audit',
  '/app/control': 'self_audit', '/app/data-quality': 'self_audit',
  '/app/risks': 'self_audit', '/app/trust': 'self_audit',
  '/app/owner-intelligence': 'self_audit', '/app/subsidiaries': 'self_audit',
  '/app/organization': 'hr', '/app/review': 'self_audit',
  '/app/chat': 'chat', '/app/live-chat': 'chat',
  '/app/crm': 'crm', '/app/leads': 'crm', '/app/quotes': 'crm',
  '/app/requests': 'crm', '/app/orders': 'crm',
  '/app/properties': 'crm', '/app/property-owners': 'crm',
  '/app/property-sales': 'crm', '/app/leases': 'crm', '/app/social': 'crm',
  '/app/discovery': 'discovery', '/app/sales-performance': 'crm', '/app/signatures': 'legal',
  '/app/finance': 'finance', '/app/payments': 'finance', '/app/payroll': 'finance',
  '/app/budgets': 'finance', '/app/cashflow': 'finance', '/app/accounting': 'finance',
  '/app/hr': 'hr', '/app/recruitment': 'hr', '/app/appraisals': 'hr', '/app/okrs': 'hr',
  '/app/merit': 'hr', '/app/personas': 'hr', '/app/staff': 'hr',
  '/app/projects': 'projects', '/app/operations': 'projects',
  '/app/inventory': 'inventory', '/app/logistics': 'inventory', '/app/equipment': 'inventory',
  '/app/lab': 'inventory', '/app/maintenance': 'inventory', '/app/infrastructure': 'inventory',
  '/app/migration': 'inventory', '/app/knowledge': 'knowledge', '/app/documents': 'knowledge',
  '/app/approvals': 'approvals', '/app/tasks': 'tasks', '/app/tickets': 'tasks', '/app/reports': 'reports',
  '/app/automations': 'automations', '/app/calendar': 'calendar', '/app/api': 'api',
  '/app/settings/api-keys': 'api', '/app/sso': 'sso', '/app/security': 'security',
}

const NAV_GROUPS: NavGroup[] = [
  { id: 'home', label: 'Home', icon: Home, items: [
    { to: '/app', label: 'Dashboard', icon: Home, toolKey: 'dashboard', end: true },
    { to: '/app/cockpit', label: 'Executive Cockpit', icon: Target, toolKey: 'dashboard' },
    { to: '/app/capture', label: 'Quick Capture', icon: Sparkles, toolKey: 'dashboard' },
    { to: '/app/activity', label: 'Activity', icon: Activity, toolKey: 'dashboard' },
    { to: '/app/scenarios', label: 'Scenarios', icon: FlaskConical, toolKey: 'dashboard' },
    { to: '/app/intelligence', label: 'Insights', icon: Brain, toolKey: 'dashboard' },
    { to: '/app/market', label: 'Market Index', icon: Globe, toolKey: 'dashboard' },
  ] },
  { id: 'reach', label: 'Reach', icon: Users2, items: [
    { to: '/app/crm', label: 'CRM', icon: Users2, toolKey: 'crm' }, { to: '/app/leads', label: 'Leads', icon: UserPlus, toolKey: 'crm' },
    { to: '/app/requests', label: 'Requests', icon: ClipboardList, toolKey: 'crm' }, { to: '/app/quotes', label: 'Quotes', icon: FileText, toolKey: 'crm' },
    { to: '/app/orders', label: 'Orders', icon: PackageOpen, toolKey: 'crm' }, { to: '/app/properties', label: 'Properties', icon: Building, toolKey: 'projects' },
    { to: '/app/property-sales', label: 'Property Sales', icon: TrendingUp, toolKey: 'projects' }, { to: '/app/social', label: 'Social', icon: Share2, toolKey: 'social' },
    { to: '/app/discovery', label: 'Discovery', icon: Search, toolKey: 'social' }, { to: '/app/chat', label: 'Chat', icon: ChatIcon, toolKey: 'chat' },
    { to: '/app/live-chat', label: 'Live Chat', icon: HeadphonesIcon, toolKey: 'tickets' }, { to: '/app/meetings', label: 'Meetings', icon: Headphones, toolKey: 'meetings' },
    { to: '/app/meeting-capture', label: 'Capture', icon: Video, toolKey: 'meetings' }, { to: '/app/meeting-analytics', label: 'Meeting Analytics', icon: BarChart3, toolKey: 'meetings' },
    { to: '/app/announcements', label: 'Announcements', icon: Megaphone, toolKey: 'dashboard' }, { to: '/app/wall', label: 'Company Wall', icon: Sparkles, toolKey: 'dashboard' },
  ] },
  { id: 'money', label: 'Money', icon: Wallet, items: [
    { to: '/app/finance', label: 'Finance & Invoices', icon: Wallet, toolKey: 'finance' }, { to: '/app/invoices', label: 'Invoices', icon: FileTextIcon, toolKey: 'finance' },
    { to: '/app/payments', label: 'Payments', icon: DollarSign, toolKey: 'finance' }, { to: '/app/budgets', label: 'Budgets', icon: Target, toolKey: 'finance' },
    { to: '/app/expenses', label: 'Expenses', icon: Receipt, toolKey: 'finance' }, { to: '/app/receipts', label: 'Receipts', icon: ScanLine, toolKey: 'finance' },
    { to: '/app/payroll', label: 'Payroll', icon: CreditCard, toolKey: 'payroll' }, { to: '/app/accounting', label: 'Accounting', icon: Calculator, toolKey: 'finance' },
  ] },
  { id: 'people', label: 'People', icon: Contact, items: [
    { to: '/app/organization', label: 'Organization', icon: Landmark, toolKey: 'people' }, { to: '/app/hr', label: 'Team', icon: Contact, toolKey: 'people' },
    { to: '/app/recruitment', label: 'Recruit', icon: Briefcase, toolKey: 'people' }, { to: '/app/appraisals', label: 'Appraisals', icon: Award, toolKey: 'people' },
    { to: '/app/okrs', label: 'Objectives', icon: Target, toolKey: 'people' }, { to: '/app/leave', label: 'Leave', icon: CalendarIcon, toolKey: 'people' },
    { to: '/app/attendance', label: 'Attendance', icon: Clock, toolKey: 'people' }, { to: '/app/organogram', label: 'Org Chart', icon: Network, toolKey: 'merit' },
  ] },
  { id: 'operations', label: 'Operations', icon: FolderKanban, items: [
    { to: '/app/tasks', label: 'Tasks', icon: CheckSquare, toolKey: 'tasks' }, { to: '/app/calendar', label: 'Calendar', icon: CalendarIcon, toolKey: 'calendar' },
    { to: '/app/time', label: 'Time Tracking', icon: Clock, toolKey: 'time-tracking' }, { to: '/app/approvals', label: 'Approvals', icon: ShieldCheck, toolKey: 'approvals' },
    { to: '/app/knowledge', label: 'Docs', icon: Book, toolKey: 'knowledge' }, { to: '/app/memory', label: 'Org Memory', icon: BookOpen, toolKey: 'knowledge' },
    { to: '/app/tickets', label: 'Support', icon: LifeBuoy, toolKey: 'tickets' }, { to: '/app/projects', label: 'Projects', icon: FolderKanban, toolKey: 'projects' },
    { to: '/app/inventory', label: 'Inventory', icon: Boxes, toolKey: 'inventory' }, { to: '/app/vendors', label: 'Vendors', icon: Truck, toolKey: 'inventory' },
    { to: '/app/purchase-orders', label: 'Purchase Orders', icon: ClipboardList, toolKey: 'inventory' }, { to: '/app/procurement', label: 'Procurement & RFQs', icon: ShoppingCart, toolKey: 'inventory' },
    { to: '/app/legal', label: 'Legal', icon: Scale, toolKey: 'settings' }, { to: '/app/services', label: 'Services', icon: Tag, toolKey: 'settings' },
    { to: '/app/requisitions', label: 'Requisitions', icon: FileText, toolKey: 'requisitions' }, { to: '/app/assets', label: 'Assets', icon: Wrench, toolKey: 'dashboard' },
  ] },
]

const SECONDARY_LINKS: NavItem[] = [
  { to: '/app/reports', label: 'Reports', icon: BarChart3, toolKey: 'reports' }, { to: '/app/review', label: 'Monthly Review', icon: CalendarIcon, toolKey: 'dashboard' },
  { to: '/app/governance', label: 'Controls', icon: Shield, toolKey: 'dashboard' }, { to: '/app/self-audit', label: 'Self-Audit', icon: Stethoscope, toolKey: 'dashboard' },
  { to: '/app/data-quality', label: 'Data Quality', icon: ShieldCheck, toolKey: 'dashboard' }, { to: '/app/risks', label: 'Risks', icon: ShieldAlert, toolKey: 'dashboard' },
  { to: '/app/trust', label: 'Trust & Recovery', icon: ShieldCheck, toolKey: 'dashboard' }, { to: '/app/owner-intelligence', label: 'Owner Intelligence', icon: Crown, toolKey: 'dashboard', ownerOnly: true },
  { to: '/app/subsidiaries', label: 'Subsidiaries', icon: Building2, toolKey: 'dashboard', ownerOnly: true }, { to: '/app/reality-gap', label: 'Reality Gap', icon: GitCompare, toolKey: 'dashboard' },
  { to: '/app/control', label: 'Audit Log', icon: ShieldCheck, toolKey: 'dashboard' }, { to: '/app/api', label: 'API & Webhooks', icon: FileTextIcon, toolKey: 'api' },
]

const MOBILE_NAV_ITEMS = [
  { to: '/app', end: true, icon: Home, label: 'Home' }, { to: '/app/capture', end: false, icon: Sparkles, label: 'Capture' },
  { to: '/app/chat', end: false, icon: ChatIcon, label: 'Chat' }, { to: '/app/more', end: false, icon: LayoutGrid, label: 'More' },
]

const FUNCTION_GROUP_PRIORITY: Record<BusinessFunction, string[]> = {
  general: ['home', 'reach', 'money', 'operations', 'people'],
  marketing: ['home', 'reach', 'money', 'operations', 'people'],
  sales: ['reach', 'home', 'money', 'operations', 'people'],
  finance: ['money', 'home', 'reach', 'operations', 'people'],
  hr: ['people', 'home', 'operations', 'reach', 'money'],
  operations: ['operations', 'home', 'money', 'reach', 'people'],
  projects: ['operations', 'home', 'reach', 'money', 'people'],
}

const SHELL_LABEL_KEYS: Record<string, string> = {
  Home: 'home', Reach: 'reach', Money: 'money', People: 'people', Operations: 'operations',
  Organization: 'organization', Calendar: 'calendar', Inventory: 'inventory', Reports: 'reports',
  Support: 'support', Notifications: 'notifications', Branding: 'branding',
  'Search or jump to…': 'searchJump', 'Quick Capture': 'quickCapture', More: 'more',
  'Upgrade to Pro': 'upgradeToPro', 'Sign out': 'signOut',
  Dashboard: 'dashboard', CRM: 'crm', Finance: 'finance', Tasks: 'tasks', Projects: 'projects',
  Chat: 'chat', Settings: 'settings', 'My Tasks': 'myTasks', Invoices: 'invoices', Payments: 'payments',
}

export default function Shell() {
  const { staff, signOut } = useAuth()
  const { t } = useLocale()
  const shellLabel = (label: string) => {
    const key = SHELL_LABEL_KEYS[label]
    return key ? t(key as any, label) : label
  }
  const { branding } = useBranding()
  const { isPrivileged, isToolAuthorized, isToolActive, activeTools } = useExperienceContext()
  const { modules: accessibleModules, loading: modulesLoading } = useAccessibleModules()
  const { loading: roleSelLoading } = useWorkspaceSelection()
  useUsageTracking()
  const { events: pulseEvents, live: pulseLive } = useBusinessPulse(staff?.business_id)
  const dbState = useDbState()
  const location = useLocation()
  const navigate = useNavigate()
  const [openGroups, setOpenGroups] = useState<Record<string, boolean>>({})
  const [expandedNavGroups, setExpandedNavGroups] = useState<Record<string, boolean>>({})
  const [userMenuOpen, setUserMenuOpen] = useState(false)
  const [sidebarPosition, setSidebarPosition] = useState<'left' | 'right'>('left')
  const [sidebarCollapsed, setSidebarCollapsed] = useState(false)
  const [mobileSidebarOpen, setMobileSidebarOpen] = useState(false)
  const [isMobileViewport, setIsMobileViewport] = useState(false)
  const mobileMenuTriggerRef = useRef<HTMLButtonElement | null>(null)
  const desktopBrandMarkRef = useRef<HTMLSpanElement | null>(null)
  const mobileBrandMarkRef = useRef<HTMLSpanElement | null>(null)

  useEffect(() => {
    const cleanups: Array<() => void> = []
    if (!branding.logo_url && desktopBrandMarkRef.current) {
      cleanups.push(mountAvenizeLiquidMark(desktopBrandMarkRef.current, 28))
    }
    if (!branding.logo_url && mobileBrandMarkRef.current) {
      cleanups.push(mountAvenizeLiquidMark(mobileBrandMarkRef.current, 20))
    }
    return () => cleanups.reverse().forEach((cleanup) => cleanup())
  }, [branding.logo_url, sidebarCollapsed])

  useEffect(() => {
    const saved = window.localStorage.getItem('avenize-sidebar-position')
    if (saved === 'right' || saved === 'left') setSidebarPosition(saved)
    const savedCollapsed = window.localStorage.getItem('avenize-sidebar-collapsed')
    if (window.matchMedia('(min-width: 768px)').matches && savedCollapsed === 'true') setSidebarCollapsed(true)
  }, [])

  useEffect(() => {
    const viewport = window.matchMedia('(max-width: 767px)')
    const syncViewport = () => { setIsMobileViewport(viewport.matches); if (viewport.matches) setSidebarCollapsed(false); else setMobileSidebarOpen(false) }
    syncViewport()
    viewport.addEventListener('change', syncViewport)
    return () => viewport.removeEventListener('change', syncViewport)
  }, [])

  useEffect(() => {
    setMobileSidebarOpen(false)
    setUserMenuOpen(false)
  }, [location.pathname])

  useEffect(() => {
    if (!mobileSidebarOpen) return
    const sidebar = document.getElementById('avenize-workspace-sidebar')
    const previousFocus = document.activeElement instanceof HTMLElement ? document.activeElement : null
    const previousOverflow = document.body.style.overflow
    const getFocusable = () => Array.from(sidebar?.querySelectorAll<HTMLElement>('a[href], button:not([disabled]), [tabindex]:not([tabindex="-1"])') ?? []).filter((element) => !element.closest('[hidden]') && element.getClientRects().length > 0)
    getFocusable()[0]?.focus()
    document.body.style.overflow = 'hidden'
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') {
        event.preventDefault()
        setMobileSidebarOpen(false)
        mobileMenuTriggerRef.current?.focus()
        return
      }
      if (event.key !== 'Tab') return
      const focusable = getFocusable()
      if (!focusable.length) return
      const first = focusable[0]
      const last = focusable[focusable.length - 1]
      if (event.shiftKey && document.activeElement === first) {
        event.preventDefault()
        last.focus()
      } else if (!event.shiftKey && document.activeElement === last) {
        event.preventDefault()
        first.focus()
      }
    }
    window.addEventListener('keydown', onKeyDown)
    return () => {
      window.removeEventListener('keydown', onKeyDown)
      document.body.style.overflow = previousOverflow
      if (sidebar?.contains(document.activeElement)) mobileMenuTriggerRef.current?.focus()
      else previousFocus?.focus()
    }
  }, [mobileSidebarOpen])

  const toggleSidebarPosition = () => {
    setSidebarPosition((current) => {
      const next = current === 'left' ? 'right' : 'left'
      window.localStorage.setItem('avenize-sidebar-position', next)
      return next
    })
  }

  const toggleSidebarCollapsed = () => {
    setSidebarCollapsed((current) => {
      const next = !current
      window.localStorage.setItem('avenize-sidebar-collapsed', String(next))
      if (next) setUserMenuOpen(false)
      return next
    })
  }

  const businessFunction = useMemo(() => deriveFunction(staff?.job_title, staff?.department, activeTools ?? []), [staff?.job_title, staff?.department, activeTools])
  const orderedGroups = useMemo(() => {
    const order = FUNCTION_GROUP_PRIORITY[businessFunction] ?? FUNCTION_GROUP_PRIORITY.general
    return [...NAV_GROUPS].sort((a, b) => order.indexOf(a.id) - order.indexOf(b.id))
  }, [businessFunction])

  const itemVisible = (item: NavItem) => {
    if (item.ownerOnly && !(staff?.role === 'owner' || staff?.role === 'admin')) return false
    if (roleSelLoading || modulesLoading) return true
    if (!item.toolKey || item.toolKey === 'settings' || item.toolKey === 'dashboard') return true
    const roleOk = isToolAuthorized(item.toolKey as any)
    if (!roleOk) return false
    if (!isPrivileged && !isToolActive(item.toolKey as any)) return false
    const mod = ROUTE_MODULE[item.to]
    if (!mod) return true
    return isPrivileged || accessibleModules.has(mod)
  }

  const groupHasActive = (group: NavGroup) => group.items.some(i => location.pathname === i.to || (i.to !== '/app' && location.pathname.startsWith(i.to)))
  const effectiveOpen = (g: NavGroup) => openGroups[g.id] ?? g.defaultOpen ?? groupHasActive(g)
  const companyName = branding.custom_name || staff?.business_name || 'My Company'
  const handleSearch = () => { const isMac = navigator.platform.includes('Mac'); document.dispatchEvent(new KeyboardEvent('keydown', { key: 'k', metaKey: isMac, ctrlKey: !isMac, bubbles: true })) }

  return (
    <div className="min-h-screen av-backdrop av-app-shell" data-avenize-surface="app" data-avenize-shell="true">
      <a href="#avenize-main-content" className="av-skip-link">Skip to main content</a>
      {mobileSidebarOpen && <button type="button" aria-label="Close workspace navigation" className="fixed inset-0 z-30 bg-black/55 backdrop-blur-[2px] md:hidden" onClick={() => setMobileSidebarOpen(false)} />}
      <aside id="avenize-workspace-sidebar" aria-label="Workspace navigation" inert={isMobileViewport && !mobileSidebarOpen} className={`av-shell-sidebar ${sidebarCollapsed ? 'w-72 md:w-16' : 'w-72 md:w-60'} shrink-0 border flex flex-col fixed inset-y-0 z-30 transition-transform duration-300 ease-out ${mobileSidebarOpen ? 'translate-x-0' : sidebarPosition === 'right' ? 'translate-x-full' : '-translate-x-full'} md:translate-x-0 ${sidebarPosition === 'right' ? 'right-0 border-l border-r-0' : 'left-0 border-r border-l-0'}`}>
        <div className={`${sidebarCollapsed ? 'px-2 justify-center' : 'px-4'} py-4 flex items-center gap-2 border-b border-[var(--av-border)]`}>
          {sidebarCollapsed ? null : <>{branding.logo_url ? <img src={branding.logo_url} alt="Company logo" className="h-7 w-auto object-contain rounded-lg" style={{ maxHeight: '28px' }} /> : <span ref={desktopBrandMarkRef} className="av-shell-brand-mark shrink-0" style={{ width: 28, height: 28 }} role="img" aria-label="Avenize" />}<div className="min-w-0 flex-1"><p className="text-sm font-semibold tracking-tight truncate text-[var(--av-text)]">{companyName}</p><p className="text-[11px] text-[var(--av-text-muted)] truncate capitalize">{staff?.role || 'workspace'}</p></div></>}
        </div>
        <div className={`${sidebarCollapsed ? 'px-2' : 'px-3'} pt-3`}><button onClick={() => navigate('/app/capture')} className={`${sidebarCollapsed ? 'w-10 h-10 mx-auto' : 'w-full py-2.5'} flex items-center justify-center gap-2 rounded-[var(--av-radius-md)] bg-[var(--av-primary)] text-[var(--av-on-primary)] text-sm font-medium hover:bg-[var(--av-primary-hover)] transition shadow-[var(--av-shadow-sm)]`} title={sidebarCollapsed ? shellLabel('Quick Capture') : undefined} aria-label={shellLabel('Quick Capture')}><Sparkles size={16} />{!sidebarCollapsed && shellLabel('Quick Capture')}</button></div>
        <nav aria-label="Primary navigation" className="flex-1 overflow-y-auto px-2 py-3 space-y-0.5">
          {orderedGroups.map((group) => { const GIcon = group.icon; const open = effectiveOpen(group); const active = groupHasActive(group); const visibleItems = group.items.filter(itemVisible); if (visibleItems.length === 0) return null; const activeIndex = visibleItems.findIndex(i => location.pathname === i.to || (i.to !== '/app' && location.pathname.startsWith(i.to))); const itemsToRender = sidebarCollapsed || expandedNavGroups[group.id] ? visibleItems : visibleItems.filter((_, index) => index < 6 || index === activeIndex); return (<div key={group.id}>
            <button aria-expanded={open} aria-controls={`nav-group-${group.id}-items`} onClick={() => setOpenGroups(s => ({ ...s, [group.id]: !open }))} className={`av-direct-manipulation ${sidebarCollapsed ? 'justify-center px-0' : 'px-2.5'} w-full flex items-center gap-2 rounded-lg py-2 text-xs font-semibold uppercase tracking-wide transition ${active ? 'text-[var(--av-text)]' : 'text-[var(--av-text-muted)] hover:text-[var(--av-text-secondary)]'}`} title={sidebarCollapsed ? shellLabel(group.label) : undefined}><GIcon size={15} strokeWidth={2.2} />{!sidebarCollapsed && <><span className="flex-1 text-left">{shellLabel(group.label)}</span><ChevronDown size={14} className={`transition-transform ${open ? '' : '-rotate-90'}`} /></>}</button>
            <div id={`nav-group-${group.id}-items`} className="ml-1 mt-0.5 space-y-0.5" hidden={!open}>{itemsToRender.map((item) => { const Icon = item.icon; return (<NavLink key={item.to} to={item.to} end={item.end} title={sidebarCollapsed ? shellLabel(item.label) : undefined} className={({ isActive }) => `av-direct-manipulation ${sidebarCollapsed ? 'justify-center px-0' : 'px-2.5'} flex items-center gap-2.5 rounded-lg py-1.5 text-sm transition ${isActive ? 'bg-[var(--av-primary-soft)] text-[var(--av-primary)] font-medium' : 'text-[var(--av-text-secondary)] hover:bg-[var(--av-surface-2)] hover:text-[var(--av-text)]'}`}><Icon size={16} strokeWidth={2} />{!sidebarCollapsed && shellLabel(item.label)}</NavLink>) })}{!sidebarCollapsed && visibleItems.length > 6 && <button type="button" aria-expanded={!!expandedNavGroups[group.id]} onClick={() => setExpandedNavGroups(current => ({ ...current, [group.id]: !current[group.id] }))} className="av-direct-manipulation w-full px-2.5 py-2 text-left text-xs font-medium text-[var(--av-primary)] hover:bg-[var(--av-primary-soft)] rounded-lg transition">{expandedNavGroups[group.id] ? 'Show less' : `Show all ${visibleItems.length}`}</button>}</div>
          </div>) })}
          <div className="pt-2 mt-2 border-t border-[var(--av-border)]">{SECONDARY_LINKS.filter(itemVisible).map((item) => { const Icon = item.icon; return (<NavLink key={item.to} to={item.to} title={sidebarCollapsed ? item.label : undefined} className={({ isActive }) => `av-direct-manipulation ${sidebarCollapsed ? 'justify-center px-0' : 'px-2.5'} flex items-center gap-2.5 rounded-lg py-1.5 text-sm transition ${item.to === '/app/owner-intelligence' && businessFunction !== 'general' ? 'text-[var(--av-text-muted)]' : ''} ${isActive ? 'bg-[var(--av-primary-soft)] text-[var(--av-primary)] font-medium' : 'text-[var(--av-text-muted)] hover:bg-[var(--av-surface-2)] hover:text-[var(--av-text)]'}`}><Icon size={16} strokeWidth={2} />{!sidebarCollapsed && item.label}</NavLink>) })}<NavLink to="/app/more" title={sidebarCollapsed ? shellLabel('More') : undefined} className={({ isActive }) => `av-direct-manipulation ${sidebarCollapsed ? 'justify-center px-0' : 'px-2.5'} flex items-center gap-2.5 rounded-lg py-1.5 text-sm transition ${isActive ? 'bg-[var(--av-primary-soft)] text-[var(--av-primary)] font-medium' : 'text-[var(--av-text-muted)] hover:bg-[var(--av-surface-2)] hover:text-[var(--av-text)]'}`}><LayoutGrid size={16} strokeWidth={2} />{!sidebarCollapsed && shellLabel('More')}</NavLink></div>
        </nav>
        <div className={`${sidebarCollapsed ? 'px-2' : 'px-3'} pb-2`}><a href="/pricing" className={`${sidebarCollapsed ? 'w-10 h-10 mx-auto justify-center' : 'w-full'} flex items-center gap-2 px-3 py-2.5 rounded-xl bg-[var(--av-primary)] text-[var(--av-on-primary)] text-sm font-medium hover:bg-[var(--av-primary-hover)] transition`} title={sidebarCollapsed ? shellLabel('Upgrade to Pro') : undefined}><Crown size={16} />{!sidebarCollapsed && <span>{shellLabel('Upgrade to Pro')}</span>}</a></div>
        <div className="relative border-t border-[var(--av-border)] flex items-center">
          <button aria-expanded={userMenuOpen} onClick={() => setUserMenuOpen(o => !o)} className={`${sidebarCollapsed ? 'justify-center px-2' : 'px-3'} flex-1 min-w-0 flex items-center gap-2.5 py-2.5 hover:bg-[var(--av-surface-2)] transition`} title={sidebarCollapsed ? (staff?.full_name ?? staff?.name ?? 'User') : undefined}><Avatar name={staff?.full_name ?? staff?.name ?? 'User'} src={staff?.avatar_url} size={32} className="shrink-0" />{!sidebarCollapsed && <><div className="min-w-0 flex-1 text-left"><p className="text-sm font-medium truncate text-[var(--av-text)]">{staff?.full_name ?? staff?.name ?? 'User'}</p><p className="text-[11px] text-[var(--av-text-muted)] truncate capitalize">{staff?.active_role ?? staff?.role ?? ''}</p></div><Settings2 size={16} className="text-[var(--av-text-muted)] shrink-0" /></>}</button>
          {!sidebarCollapsed && <button type="button" onClick={toggleSidebarPosition} className="hidden md:inline-flex mr-2 shrink-0 rounded-lg p-2 text-[var(--av-text-muted)] hover:bg-[var(--av-surface-2)] hover:text-[var(--av-text)] transition" aria-label={sidebarPosition === 'left' ? 'Move taskbar to right' : 'Move taskbar to left'} title={sidebarPosition === 'left' ? 'Move taskbar to right' : 'Move taskbar to left'}><ArrowLeftRight size={16} /></button>}
          <button type="button" onClick={toggleSidebarCollapsed} className="hidden md:inline-flex shrink-0 rounded-lg p-2 mr-1 text-[var(--av-text-muted)] hover:bg-[var(--av-surface-2)] hover:text-[var(--av-text)] transition" aria-label={sidebarCollapsed ? 'Expand taskbar' : 'Collapse taskbar'} title={sidebarCollapsed ? 'Expand taskbar' : 'Collapse taskbar'}>{sidebarCollapsed ? <PanelLeftOpen size={17} /> : <PanelLeftClose size={17} />}</button>
          {userMenuOpen && !sidebarCollapsed && (<div id="shell-user-menu" className="absolute bottom-full left-0 right-0 mb-1 mx-3 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] shadow-[var(--av-shadow-lg)] overflow-hidden"><UserMenuItem to="/app/settings" icon={SettingsIcon} label={shellLabel('Settings')} onClick={() => setUserMenuOpen(false)} /><UserMenuItem to="/app/branding" icon={Palette} label={shellLabel('Branding')} onClick={() => setUserMenuOpen(false)} /><UserMenuItem to="/app/notifications" icon={Bell} label={shellLabel('Notifications')} onClick={() => setUserMenuOpen(false)} /><div className="border-t border-[var(--av-border)]"><RoleSwitcher /></div><div className="border-t border-[var(--av-border)]"><button onClick={() => { setUserMenuOpen(false); signOut() }} className="w-full flex items-center gap-2.5 px-3 py-2.5 text-sm text-[var(--av-danger)] hover:bg-[var(--av-danger-soft)] transition"><LogOut size={16} />{shellLabel('Sign out')}</button></div></div>)}
        </div>
      </aside>
      <header className={`av-shell-header hidden md:flex items-center gap-3 fixed top-0 h-14 px-6 border-b z-20 ${sidebarCollapsed ? (sidebarPosition === 'right' ? 'left-0 right-16' : 'left-16 right-0') : (sidebarPosition === 'right' ? 'left-0 right-60' : 'left-60 right-0')}`}><button onClick={handleSearch} className="av-shell-search flex items-center gap-2 flex-1 max-w-xl rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-sm text-[var(--av-text-muted)] hover:border-[var(--av-border-strong)] transition"><Search size={16} /><span>{shellLabel('Search or jump to…')}</span><kbd className="ml-auto text-[10px] font-mono px-1.5 py-0.5 rounded bg-[var(--av-surface-3)] text-[var(--av-text-muted)]">⌘K</kbd></button><div className="ml-auto flex items-center gap-1">{pulseEvents.length > 0 && <a href="/app/activity" title={pulseLive ? 'Live — business is active' : 'Recent activity'} className="flex items-center gap-1.5 rounded-lg px-2.5 py-1.5 text-xs font-medium text-[var(--av-text-muted)] hover:bg-[var(--av-surface-2)] transition"><span className={`inline-block h-2 w-2 rounded-full ${pulseLive ? 'bg-[var(--av-success)] animate-pulse' : 'bg-[var(--av-text-disabled)]'}`} />{pulseEvents.length}</a>}<SubsidiarySwitcher /><button onClick={() => navigate('/app/ask')} className="hidden sm:inline-flex items-center gap-1.5 av-ask-button rounded-xl px-4 min-h-10 text-sm font-semibold text-white transition hover:shadow-md"><Sparkles size={14} />Ask Avenize</button><NotificationBell /></div></header>
      <header className="av-shell-header md:hidden flex min-h-14 items-center justify-between gap-2 px-3 py-2 border-b sticky top-0 z-20"><div className="min-w-0 flex-1 flex items-center gap-2"><button ref={mobileMenuTriggerRef} type="button" onClick={() => setMobileSidebarOpen(true)} aria-label="Open workspace navigation" aria-controls="avenize-workspace-sidebar" aria-expanded={mobileSidebarOpen} className="inline-flex min-h-10 min-w-10 items-center justify-center rounded-xl text-[var(--av-text)] hover:bg-[var(--av-surface-2)]"><Menu size={20}/></button>{branding.logo_url ? <img src={branding.logo_url} alt="Company logo" className="h-5 w-auto object-contain" /> : <span ref={mobileBrandMarkRef} className="av-shell-brand-mark shrink-0" style={{ width: 20, height: 20 }} role="img" aria-label="Avenize" />}<span className="text-sm font-semibold tracking-tight truncate text-[var(--av-text)]">{companyName}</span></div><div className="shrink-0 flex items-center gap-0.5"><button type="button" onClick={handleSearch} aria-label={shellLabel("Search or jump to…")} title={shellLabel("Search or jump to…")} className="inline-flex min-h-10 min-w-10 items-center justify-center rounded-full text-[var(--av-text-muted)] hover:bg-[var(--av-surface-2)]"><Search size={18}/></button><SubsidiarySwitcher /><NotificationBell /><button onClick={() => navigate('/app/ask')} title={shellLabel('Ask Avenize')} aria-label={shellLabel('Ask Avenize')} className="inline-flex min-h-10 min-w-10 items-center justify-center rounded-full px-2 text-[var(--av-primary)] hover:bg-[var(--av-primary-soft)]"><Sparkles size={17} strokeWidth={2} /><span className="sr-only">Ask</span></button></div></header>
      <main id="avenize-main-content" tabIndex={-1} data-avenize-surface="workspace" data-avenize-perspective="see-understand-decide-act-learn-improve" className={`md:mt-14 p-4 md:p-6 pb-28 md:pb-8 ${sidebarCollapsed ? (sidebarPosition === 'right' ? 'md:ml-0 md:mr-16' : 'md:ml-16 md:mr-0') : (sidebarPosition === 'right' ? 'md:ml-0 md:mr-60' : 'md:ml-60 md:mr-0')}`}><Outlet /></main>
      <ToolOnboardingPopup toolKey={TOOL_KEY_MAP[location.pathname] || ''} />
      <nav aria-label="Mobile navigation" className="av-shell-nav md:hidden fixed bottom-0 left-0 right-0 border-t px-2 pt-1.5 pb-[calc(0.375rem+env(safe-area-inset-bottom))] z-20"><div className="flex items-center justify-around">{MOBILE_NAV_ITEMS.map((item) => { const Icon = item.icon; return (<NavLink key={item.to} to={item.to} end={item.end} className={({ isActive }) => `av-direct-manipulation av-mobile-nav-item flex min-h-11 min-w-16 flex-1 flex-col items-center justify-center gap-0.5 px-2 py-1 rounded-xl transition ${isActive ? 'text-[var(--av-primary)]' : 'text-[var(--av-text-muted)]'}`}><Icon size={20} strokeWidth={2} /><span className="text-[10px] font-medium">{shellLabel(item.label)}</span></NavLink>) })}</div></nav>
    </div>
  )
}

function UserMenuItem({ to, icon: Icon, label, onClick }: { to: string; icon: typeof Home; label: string; onClick: () => void }) {
  return <NavLink to={to} onClick={onClick} className="flex items-center gap-2.5 px-3 py-2.5 text-sm text-[var(--av-text)] hover:bg-[var(--av-surface-2)] transition"><Icon size={16} className="text-[var(--av-text-muted)]" />{label}</NavLink>
}
