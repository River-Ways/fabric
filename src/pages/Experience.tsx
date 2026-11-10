import { lazy, Suspense, useEffect, useMemo, useRef, useState, type KeyboardEvent } from 'react'
import { Link } from 'react-router-dom'
import {
  ArrowLeft,
  ArrowRight,
  BarChart3,
  Boxes,
  CalendarClock,
  CircleDollarSign,
  ClipboardList,
  FileText,
  FolderKanban,
  LayoutDashboard,
  MessagesSquare,
  Receipt,
  ShieldCheck,
  Sparkles,
  UserRound,
  Users,
  Workflow,
} from 'lucide-react'
import {
  CAPABILITY_AREAS,
  EXPLORER_MODULE_KEYS,
  REGISTRATION_STEPS,
} from '../lib/productExplorer'
import { TOOLS } from '../lib/useToolAccess'
import { mountAvenizeLiquidMark } from '../components/AvenizeLiquidMark'
import { mountAvenizeShaderField } from '../components/AvenizeShaderField'

const AvenizeBusinessConstellation = lazy(() => import('../components/AvenizeBusinessConstellation'))

/**
 * /experience — explore what Avenize does, then register.
 *
 * This is a real-customer exploration surface, not a demo. There is no
 * fabricated business here: every panel describes a capability Avenize
 * genuinely has, names the real modules that deliver it, and states honestly
 * what a brand-new workspace looks like before the customer has added
 * anything. Registration is the single next step.
 *
 * The accessible shell (token-only styling, WAI-ARIA tablist with roving
 * tabindex, reduced-motion parity, 44px targets) is carried over from the
 * earlier implementation; the fabricated records are not.
 */

const AREA_ICONS: Record<string, typeof LayoutDashboard> = {
  work: FolderKanban,
  revenue: CircleDollarSign,
  money: Receipt,
  people: Users,
  operations: Workflow,
}

const MODULE_ICONS: Record<string, typeof LayoutDashboard> = {
  dashboard: LayoutDashboard,
  crm: Users,
  projects: FolderKanban,
  finance: CircleDollarSign,
  quotes: FileText,
  payments: Receipt,
  accounting: BarChart3,
  people: UserRound,
  inventory: Boxes,
  reports: BarChart3,
  tasks: ClipboardList,
  campaigns: Sparkles,
  social: Sparkles,
  automations: Workflow,
  tickets: MessagesSquare,
  chat: MessagesSquare,
  approvals: ShieldCheck,
  requisitions: ClipboardList,
  meetings: CalendarClock,
  knowledge: FileText,
  calendar: CalendarClock,
  merit: Sparkles,
}

export default function Experience() {
  const [index, setIndex] = useState(0)
  const tabRefs = useRef<Array<HTMLButtonElement | null>>([])
  const panelRef = useRef<HTMLDivElement | null>(null)
  const liquidMarkRef = useRef<HTMLSpanElement | null>(null)
  const shaderRef = useRef<HTMLDivElement | null>(null)
  const sceneRef = useRef<HTMLDivElement | null>(null)
  const [sceneReady, setSceneReady] = useState(false)

  const area = CAPABILITY_AREAS[index]

  useEffect(() => {
    const cleanups: Array<() => void> = []
    if (liquidMarkRef.current) cleanups.push(mountAvenizeLiquidMark(liquidMarkRef.current, 20))
    if (shaderRef.current) cleanups.push(mountAvenizeShaderField(shaderRef.current))
    return () => cleanups.reverse().forEach((cleanup) => cleanup())
  }, [])

  useEffect(() => {
    const target = sceneRef.current
    if (!target || window.matchMedia('(prefers-reduced-motion: reduce)').matches) return
    if (window.matchMedia('(max-width: 640px)').matches) return

    const probe = document.createElement('canvas')
    const context = probe.getContext('webgl2') || probe.getContext('webgl')
    if (!context) return
    context.getExtension('WEBGL_lose_context')?.loseContext()

    if (!('IntersectionObserver' in window)) {
      setSceneReady(true)
      return
    }

    const observer = new IntersectionObserver((entries) => {
      if (entries.some((entry) => entry.isIntersecting)) {
        setSceneReady(true)
        observer.disconnect()
      }
    }, { rootMargin: '100px 0px' })
    observer.observe(target)
    return () => observer.disconnect()
  }, [])

  useEffect(() => {
    if (!sceneReady) return
    const key = area.id === 'revenue' ? 'customer' : area.id === 'operations' ? 'work' : area.id
    window.dispatchEvent(new CustomEvent('avenize:map-select', { detail: key }))
  }, [area.id, sceneReady])

  // Real labels for the modules this area names, resolved from the actual
  // catalog so the page can never show a name the product does not use.
  const moduleLabels = useMemo(() => {
    const byKey = new Map(TOOLS.map((tool) => [tool.key as string, tool.label]))
    return area.modules.map((key) => ({ key, label: byKey.get(key) ?? key }))
  }, [area])

  function select(next: number) {
    const clamped = Math.max(0, Math.min(CAPABILITY_AREAS.length - 1, next))
    setIndex(clamped)
    tabRefs.current[clamped]?.focus()
  }

  function onKeyDown(event: KeyboardEvent<HTMLButtonElement>) {
    const last = CAPABILITY_AREAS.length - 1
    switch (event.key) {
      case 'ArrowRight':
        event.preventDefault()
        select(index === last ? 0 : index + 1)
        break
      case 'ArrowLeft':
        event.preventDefault()
        select(index === 0 ? last : index - 1)
        break
      case 'Home':
        event.preventDefault()
        select(0)
        break
      case 'End':
        event.preventDefault()
        select(last)
        break
      default:
        break
    }
  }

  return (
    <div className="av-exp" data-avenize-surface="public">
      <header className="av-exp-top">
        <Link to="/" className="av-exp-top__back" aria-label="Back to home">
          <span ref={liquidMarkRef} className="av-exp-top__mark" aria-hidden="true" />
          <ArrowLeft size={16} aria-hidden="true" />
          <span>Back to home</span>
        </Link>
        <span className="av-exp-top__type">Product explorer</span>
      </header>

      <section className="av-exp-hero" aria-labelledby="av-exp-title">
        <div ref={shaderRef} className="av-exp-hero__shader" aria-hidden="true" />
        <div className="av-exp-hero__layout">
          <div className="av-exp-hero__inner">
            <p className="av-exp-kicker">What Avenize actually does</p>
            <h1 id="av-exp-title" className="av-exp-hero__title">
              Explore Avenize before you sign up.
            </h1>
            <p className="av-exp-hero__lede">
              Five questions every business owner asks, and the real modules that answer them. Nothing
              here is a mock-up or a sample company — and once you register, your own workspace starts
              honestly empty until you add your first record.
            </p>
            <div className="av-exp-hero__facts">
              <span className="av-exp-fact">
                <span className="av-exp-fact__label">No demo data</span>
                <span className="av-exp-fact__value">Your workspace, your records</span>
              </span>
              <span className="av-exp-fact">
                <span className="av-exp-fact__label">Real capabilities</span>
                <span className="av-exp-fact__value">{EXPLORER_MODULE_KEYS.length} live modules</span>
              </span>
              <span className="av-exp-fact">
                <span className="av-exp-fact__label">Next step</span>
                <span className="av-exp-fact__value">Create your business</span>
              </span>
            </div>
          </div>
          <div
            ref={sceneRef}
            className="av-exp-hero__visual"
            aria-hidden="true"
            data-avenize-scene="experience"
          >
            <div className="av-exp-hero__visual-fallback" />
            {sceneReady && (
              <Suspense fallback={null}>
                <AvenizeBusinessConstellation />
              </Suspense>
            )}
            <span className="av-exp-hero__visual-caption">One business · shared context</span>
          </div>
        </div>
      </section>

      <div className="av-exp-shell">
        <div className="av-exp-stages" role="tablist" aria-label="Avenize capability areas">
          {CAPABILITY_AREAS.map((item, position) => {
            const Icon = AREA_ICONS[item.id] ?? LayoutDashboard
            const selected = position === index
            return (
              <button
                key={item.id}
                ref={(node) => {
                  tabRefs.current[position] = node
                }}
                type="button"
                role="tab"
                id={`av-exp-tab-${item.id}`}
                aria-selected={selected}
                aria-controls="av-exp-panel"
                tabIndex={selected ? 0 : -1}
                className="av-exp-stage"
                data-active={selected}
                onClick={() => setIndex(position)}
                onKeyDown={onKeyDown}
              >
                <span className="av-exp-stage__num">{position + 1}</span>
                <Icon size={18} aria-hidden="true" />
                <span className="av-exp-stage__name">{item.label}</span>
              </button>
            )
          })}
        </div>

        <div
          ref={panelRef}
          id="av-exp-panel"
          role="tabpanel"
          aria-labelledby={`av-exp-tab-${area.id}`}
          tabIndex={-1}
          className="av-exp-panel"
        >
          <div className="av-exp-panel__head">
            <p className="av-exp-panel__eyebrow">{area.question}</p>
            <h2 className="av-exp-panel__title">{area.label}</h2>
          </div>

          <div className="av-exp-grid">
            <article className="av-exp-card">
              <div className="av-exp-card__head">
                <h3 className="av-exp-card__title">The problem</h3>
              </div>
              <p className="av-exp-panel__lede">{area.problem}</p>
            </article>

            <article className="av-exp-card">
              <div className="av-exp-card__head">
                <h3 className="av-exp-card__title">How Avenize solves it</h3>
                <span className="av-exp-card__meta">{moduleLabels.length} modules</span>
              </div>
              <ul className="av-exp-capabilities">
                {area.capabilities.map((capability) => (
                  <li key={capability.name} className="av-exp-capability">
                    <span className="av-exp-capability__name">{capability.name}</span>
                    <span className="av-exp-capability__detail">{capability.detail}</span>
                  </li>
                ))}
              </ul>
              <div className="av-exp-modules">
                {moduleLabels.map((module) => {
                  const Icon = MODULE_ICONS[module.key] ?? LayoutDashboard
                  return (
                    <span key={module.key} className="av-exp-tag">
                      <Icon size={14} aria-hidden="true" />
                      {module.label}
                    </span>
                  )
                })}
              </div>
            </article>

            <article className="av-exp-card av-exp-card--honest">
              <div className="av-exp-card__head">
                <h3 className="av-exp-card__title">{area.dayOne.title}</h3>
              </div>
              <p className="av-exp-panel__lede">{area.dayOne.empty}</p>
              <p className="av-exp-firststep">
                <Sparkles size={15} aria-hidden="true" />
                <span>First step: {area.dayOne.firstStep}</span>
              </p>
            </article>
          </div>

          <div className="av-exp-nav">
            <button
              type="button"
              className="av-exp-btn av-exp-btn--ghost"
              onClick={() => select(index - 1)}
              disabled={index === 0}
            >
              <ArrowLeft size={16} aria-hidden="true" />
              Previous
            </button>
            <span className="av-exp-nav__position">
              {index + 1} of {CAPABILITY_AREAS.length}
            </span>
            <button
              type="button"
              className="av-exp-btn"
              onClick={() => select(index + 1)}
              disabled={index === CAPABILITY_AREAS.length - 1}
            >
              Next
              <ArrowRight size={16} aria-hidden="true" />
            </button>
          </div>
        </div>
      </div>

      <section className="av-exp-register" aria-labelledby="av-exp-register-title">
        <h2 id="av-exp-register-title" className="av-exp-register__title">
          Ready to see it with your own data?
        </h2>
        <ol className="av-exp-steps">
          {REGISTRATION_STEPS.map((item, position) => (
            <li key={item.step} className="av-exp-step">
              <span className="av-exp-step__num">{position + 1}</span>
              <span className="av-exp-step__body">
                <span className="av-exp-step__name">{item.step}</span>
                <span className="av-exp-step__detail">{item.detail}</span>
              </span>
            </li>
          ))}
        </ol>
        <div className="av-exp-register__actions">
          <Link to="/signup" className="av-exp-btn av-exp-btn--primary">
            Create your business
            <ArrowRight size={16} aria-hidden="true" />
          </Link>
          <Link to="/login" className="av-exp-btn av-exp-btn--ghost">
            Sign in
          </Link>
        </div>
      </section>
    </div>
  )
}
