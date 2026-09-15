import { NavLink, Outlet, useLocation, useNavigate } from 'react-router-dom'
import { useEffect, useMemo, useState } from 'react'
import { Activity, ArrowLeftRight, BarChart3, CalendarDays, CheckSquare, ChevronDown, Command, Contact, Crown, Home, LayoutGrid, PanelLeftClose, PanelLeftOpen, Search, Settings2, Sparkles, TrendingUp, Users2, Wallet, X } from 'lucide-react'
import { useAuth } from '../lib/AuthContext'
import { useBranding } from '../lib/BrandingContext'
import { useExperienceContext } from '../lib/useExperienceContext'
import { useAccessibleModules } from '../lib/useModuleAccess'
import { AvenizeMark } from './AvenizeMark'
import NotificationBell from './NotificationBell'
import { SubsidiarySwitcher } from './SubsidiarySwitcher'
import RoleSwitcher from './RoleSwitcher'

type Item = { to: string; label: string; icon: typeof Home; tool?: string; end?: boolean }
type Group = { id: string; label: string; items: Item[] }

const GROUPS: Group[] = [
  { id:'today', label:'Today', items:[
    {to:'/app',label:'Home',icon:Home,end:true}, {to:'/app/tasks',label:'Attention & work',icon:Activity,tool:'tasks'}, {to:'/app/calendar',label:'Today’s schedule',icon:CalendarDays,tool:'calendar'},
  ]},
  { id:'work', label:'Work', items:[
    {to:'/app/tasks',label:'Tasks',icon:CheckSquare,tool:'tasks'}, {to:'/app/crm',label:'Customers',icon:Users2,tool:'crm'}, {to:'/app/hr',label:'People',icon:Contact,tool:'people'}, {to:'/app/projects',label:'Projects',icon:LayoutGrid,tool:'projects'},
  ]},
  { id:'business', label:'Business', items:[
    {to:'/app/finance',label:'Revenue & money',icon:Wallet,tool:'finance'}, {to:'/app/reports',label:'Reports',icon:BarChart3,tool:'reports'}, {to:'/app/intelligence',label:'Insights',icon:TrendingUp,tool:'dashboard'},
  ]},
  { id:'create', label:'Create', items:[{to:'/app/capture',label:'Capture',icon:Sparkles,end:false}]},
]

const MOBILE = [
  {to:'/app',label:'Today',icon:Home,end:true}, {to:'/app/tasks',label:'Work',icon:CheckSquare}, {to:'/app/capture',label:'Capture',icon:Sparkles}, {to:'/app/ask',label:'Sarah',icon:Sparkles}, {to:'/app/more',label:'More',icon:LayoutGrid},
]

export default function RedesignedShell() {
  const { staff, signOut } = useAuth()
  const { branding } = useBranding()
  const { isPrivileged, isToolAuthorized, isToolActive } = useExperienceContext()
  const { modules } = useAccessibleModules()
  const location = useLocation()
  const navigate = useNavigate()
  const [collapsed, setCollapsed] = useState(false)
  const [right, setRight] = useState(false)
  const [menuOpen, setMenuOpen] = useState(false)
  const [open, setOpen] = useState<Record<string, boolean>>({ today:true, work:true, business:true, create:true })

  useEffect(() => { setCollapsed(window.localStorage.getItem('avenize-sidebar-collapsed') === 'true'); setRight(window.localStorage.getItem('avenize-sidebar-position') === 'right') }, [])
  const toggleCollapsed = () => setCollapsed(v => { const n=!v; window.localStorage.setItem('avenize-sidebar-collapsed',String(n)); return n })
  const toggleRight = () => setRight(v => { const n=!v; window.localStorage.setItem('avenize-sidebar-position',String(n)); return n })
  const command = () => { const mac = navigator.platform.includes('Mac'); document.dispatchEvent(new KeyboardEvent('keydown',{key:'k',metaKey:mac,ctrlKey:!mac,bubbles:true})) }
  const company = branding.custom_name || staff?.business_name || 'My Company'
  const visible = (item: Item) => {
    if (!item.tool || item.tool === 'dashboard') return true
    if (!isToolAuthorized(item.tool as any)) return false
    if (!isPrivileged && !isToolActive(item.tool as any)) return false
    return true
  }
  const activeGroup = useMemo(() => GROUPS.find(g => g.items.some(i => location.pathname === i.to || (!i.end && location.pathname.startsWith(i.to))))?.id, [location.pathname])

  return <div className="av-redesigned-shell min-h-screen bg-[var(--av-canvas)] text-[var(--av-ink)]">
    <aside className={`av-redesigned-sidebar hidden md:flex fixed inset-y-0 z-40 flex-col ${right?'right-0':'left-0'} ${collapsed?'w-[68px]':'w-[244px]'}`}>
      <div className={`flex items-center gap-3 border-b border-[var(--av-line)] ${collapsed?'justify-center px-2':'px-4'} py-4`}>
        <AvenizeMark size={collapsed?24:28}/>
        {!collapsed && <div className="min-w-0"><strong className="block truncate text-sm">{company}</strong><span className="block truncate text-[11px] text-[var(--av-ink-3)]">{staff?.active_role || staff?.role || 'Workspace'}</span></div>}
      </div>
      <button type="button" onClick={() => navigate('/app/capture')} className={`mx-3 mt-4 ${collapsed?'h-10 px-0 justify-center':'h-11 px-3'} flex items-center gap-2 rounded-xl bg-[#111] text-white text-sm font-semibold`}><Sparkles size={16}/>{!collapsed && 'Capture something'}</button>
      <nav className="flex-1 overflow-y-auto px-3 py-4">
        {GROUPS.map(group => { const items=group.items.filter(visible); if(!items.length)return null; const isOpen=open[group.id] ?? group.id===activeGroup; return <div key={group.id} className="mb-5"><button type="button" onClick={()=>setOpen(s=>({...s,[group.id]:!isOpen}))} className={`w-full ${collapsed?'justify-center':'justify-between'} flex items-center gap-2 px-2 py-1.5 text-[10px] font-bold uppercase tracking-[.13em] text-[var(--av-ink-3)]`} title={collapsed?group.label:undefined}><span className="flex items-center gap-2">{group.id==='today'?<Home size={13}/>:group.id==='work'?<CheckSquare size={13}/>:group.id==='business'?<TrendingUp size={13}/>:<Sparkles size={13}/>} {!collapsed&&group.label}</span>{!collapsed&&<ChevronDown size={13} className={isOpen?'':'-rotate-90'}/>}</button>{isOpen&&!collapsed&&<div className="mt-1 grid gap-1">{items.map(item=><NavLink key={`${item.to}-${item.label}`} to={item.to} end={item.end} className={({isActive})=>`flex items-center gap-3 min-h-10 px-3 rounded-xl text-sm transition ${isActive?'bg-[#111] text-white font-semibold':'text-[var(--av-ink-2)] hover:bg-[var(--av-surface-2)]'}`}><item.icon size={17}/><span className="truncate">{item.label}</span></NavLink>)}</div>}{isOpen&&collapsed&&<div className="mt-1 grid gap-1">{items.map(item=><NavLink key={`${item.to}-${item.label}`} to={item.to} end={item.end} title={item.label} className={({isActive})=>`mx-auto flex h-10 w-10 items-center justify-center rounded-xl ${isActive?'bg-[#111] text-white':'text-[var(--av-ink-2)] hover:bg-[var(--av-surface-2)]'}`}><item.icon size={17}/></NavLink>)}</div>}</div>})}
      </nav>
      <div className="border-t border-[var(--av-line)] p-3 grid gap-2">
        <a href="/pricing" className={`flex items-center gap-2 ${collapsed?'justify-center':'px-3'} h-10 rounded-xl bg-[var(--av-surface-2)] text-sm font-semibold`}><Crown size={16}/>{!collapsed&&'Upgrade'}</a>
        <div className="flex items-center gap-1"><button type="button" onClick={toggleRight} className="h-9 w-9 grid place-items-center rounded-lg hover:bg-[var(--av-surface-2)]" title="Move navigation"><ArrowLeftRight size={15}/></button><button type="button" onClick={toggleCollapsed} className="h-9 flex-1 grid place-items-center rounded-lg hover:bg-[var(--av-surface-2)]" title={collapsed?'Expand navigation':'Collapse navigation'}>{collapsed?<PanelLeftOpen size={16}/>:<PanelLeftClose size={16}/>}</button></div>
        <div className="relative"><button type="button" onClick={()=>setMenuOpen(v=>!v)} className={`w-full flex items-center gap-2 ${collapsed?'justify-center':'px-2'} py-2 rounded-xl hover:bg-[var(--av-surface-2)]`}><span className="h-8 w-8 rounded-full bg-[#111] text-white grid place-items-center text-xs font-bold">{(staff?.full_name||staff?.name||'?').slice(0,1).toUpperCase()}</span>{!collapsed&&<span className="min-w-0 flex-1 text-left"><strong className="block truncate text-xs">{staff?.full_name||staff?.name||'User'}</strong><small className="block truncate text-[10px] text-[var(--av-ink-3)]">{staff?.active_role||staff?.role||''}</small></span>}<Settings2 size={15}/></button>{menuOpen&&!collapsed&&<div className="absolute bottom-full left-0 right-0 mb-2 overflow-hidden rounded-xl border border-[var(--av-line)] bg-white shadow-xl"><NavLink to="/app/settings" className="block px-3 py-2.5 text-sm hover:bg-[var(--av-surface-2)]" onClick={()=>setMenuOpen(false)}>Settings</NavLink><div className="border-t border-[var(--av-line)]"><RoleSwitcher/></div><button type="button" onClick={()=>void signOut()} className="w-full border-t border-[var(--av-line)] px-3 py-2.5 text-left text-sm text-[var(--av-bad)]">Sign out</button></div>}</div>
      </div>
    </aside>

    <header className={`av-redesigned-header hidden md:flex fixed top-0 z-30 h-16 items-center gap-3 ${right?(collapsed?'left-0 right-[68px]':'left-0 right-[244px]'):(collapsed?'left-[68px] right-0':'left-[244px] right-0')}`}>
      <button type="button" onClick={command} className="flex min-w-0 w-[420px] items-center gap-2 rounded-xl border border-[var(--av-line)] bg-white px-3 h-10 text-sm text-[var(--av-ink-3)]"><Search size={16}/><span className="flex-1 text-left">Search or do anything</span><kbd className="flex items-center gap-1 rounded-md bg-[var(--av-surface-2)] px-1.5 py-0.5 text-[10px]"><Command size={10}/>K</kbd></button>
      <div className="ml-auto flex items-center gap-2"><SubsidiarySwitcher/><button type="button" onClick={()=>navigate('/app/ask')} className="h-10 rounded-xl bg-[#111] px-3 text-sm font-semibold text-white flex items-center gap-2"><Sparkles size={15}/>Ask Sarah</button><NotificationBell/></div>
    </header>

    <header className="av-redesigned-mobile-header md:hidden sticky top-0 z-30 flex h-14 items-center gap-2 border-b border-[var(--av-line)] bg-white/95 px-4"><AvenizeMark size={21}/><strong className="min-w-0 flex-1 truncate text-sm">{company}</strong><NotificationBell/><button type="button" onClick={()=>navigate('/app/ask')} className="h-9 rounded-lg bg-[#111] px-2.5 text-xs font-semibold text-white">Ask</button></header>
    <main className={`av-redesigned-main min-h-screen pt-16 pb-10 ${right?(collapsed?'md:mr-[68px]':'md:mr-[244px]'):(collapsed?'md:ml-[68px]':'md:ml-[244px]')}`}><div className="mx-auto max-w-[1240px] px-4 py-6 md:px-7"><Outlet/></div></main>
    <nav className="av-redesigned-mobile-nav md:hidden fixed bottom-0 left-0 right-0 z-40 border-t border-[var(--av-line)] bg-white/96 px-2 pb-[env(safe-area-inset-bottom)]"><div className="grid grid-cols-5 gap-1 py-2">{MOBILE.map(item=><NavLink key={item.to} to={item.to} end={item.end} className={({isActive})=>`flex min-h-12 flex-col items-center justify-center gap-1 rounded-xl text-[10px] font-semibold ${isActive?'bg-[#111] text-white':'text-[var(--av-ink-3)]'}`}><item.icon size={18}/>{item.label}</NavLink>)}</div></nav>
  </div>
}
