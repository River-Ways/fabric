import { useMemo, useRef, useState, type KeyboardEvent } from 'react'
import { Link } from 'react-router-dom'
import {
  ArrowLeft,
  ArrowRight,
  BriefcaseBusiness,
  CalendarClock,
  Check,
  ChevronRight,
  CircleAlert,
  CircleCheck,
  Clock,
  FileText,
  Flag,
  Info,
  ListChecks,
  Sparkles,
  TrendingUp,
  UserRound,
  Users,
} from 'lucide-react'
import { AvenizeMark } from '../components/AvenizeMark'
import {
  BUSINESS,
  CASH_TREND,
  CUSTOMERS,
  DEALS,
  PROJECTS,
  STAFF,
  STAGES,
  attentionItems,
  blockingTask,
  dealForProject,
  formatMoney,
  formatMoneyShort,
  getCustomer,
  getStaff,
  invoiceTotal,
  invoicesForProject,
  moneySummaryForProject,
  nextBestAction,
  projectsForCustomer,
  tasksForProject,
  tasksForStaff,
  type StageId,
  type Tone,
} from '../lib/northstarDemo'

const MAX_CASH = Math.max(...CASH_TREND.map((point) => Math.max(point.inflow, point.outflow)))

function ToneTag({ tone, children }: { tone: Tone | 'danger'; children: React.ReactNode }) {
  return (
    <span className="av-exp-tag" data-tone={tone}>
      {children}
    </span>
  )
}

function Progress({ value, tone = 'neutral' }: { value: number; tone?: 'neutral' | 'attention' }) {
  return (
    <div
      className="av-exp-progress"
      role="progressbar"
      aria-valuenow={value}
      aria-valuemin={0}
      aria-valuemax={100}
      aria-label={`${value}% complete`}
    >
      <div className="av-exp-progress__bar" data-tone={tone} style={{ width: `${value}%` }} />
    </div>
  )
}

export default function Experience() {
  const [stageIndex, setStageIndex] = useState(0)
  const [selectedCustomer, setSelectedCustomer] = useState('acme')
  const [selectedProject, setSelectedProject] = useState('acme-rollout')
  const stageTabRefs = useRef<Array<HTMLButtonElement | null>>([])
  const panelRef = useRef<HTMLDivElement | null>(null)

  const stage = STAGES[stageIndex]
  const customer = getCustomer(selectedCustomer) ?? CUSTOMERS[0]
  const project = PROJECTS.find((item) => item.id === selectedProject) ?? PROJECTS[0]

  const goToStage = (id: StageId) => {
    const index = STAGES.findIndex((item) => item.id === id)
    if (index >= 0) setStageIndex(index)
  }

  const goToCustomer = (id: string) => {
    setSelectedCustomer(id)
    const first = projectsForCustomer(id)[0]
    if (first) setSelectedProject(first.id)
    goToStage('customer')
  }

  const goToProject = (id: string) => {
    const target = PROJECTS.find((item) => item.id === id)
    if (target) {
      setSelectedProject(id)
      setSelectedCustomer(target.customerId)
    }
    goToStage('project')
  }

  const handleStageKeyDown = (event: KeyboardEvent<HTMLButtonElement>, index: number) => {
    let next = index
    if (event.key === 'ArrowRight' || event.key === 'ArrowDown') next = (index + 1) % STAGES.length
    else if (event.key === 'ArrowLeft' || event.key === 'ArrowUp') next = (index - 1 + STAGES.length) % STAGES.length
    else if (event.key === 'Home') next = 0
    else if (event.key === 'End') next = STAGES.length - 1
    else return
    event.preventDefault()
    setStageIndex(next)
    stageTabRefs.current[next]?.focus()
  }

  const summary = useMemo(() => moneySummaryForProject(project.id), [project.id])
  const alerts = useMemo(() => attentionItems(), [])
  const action = useMemo(() => nextBestAction(), [])

  return (
    <div className="av-exp">
      <a href="#av-exp-main" className="av-skip-link">
        Skip to the business experience
      </a>

      <header className="av-exp-top">
        <Link to="/" className="av-exp-top__brand" aria-label="Avenize home">
          <span className="av-exp-top__mark">
            <AvenizeMark size={20} aria-label="Avenize" />
          </span>
          <span className="av-exp-top__name">AVENIZE</span>
          <span className="av-exp-top__type">Business OS</span>
        </Link>
        <div className="av-exp-top__actions">
          <Link to="/" className="av-exp-top__back" aria-label="Back to home">
            <ArrowLeft size={16} aria-hidden="true" />
            <span>Back to home</span>
          </Link>
          <Link to="/signup" className="av-exp-top__cta">
            Start with Avenize
            <ArrowRight size={15} />
          </Link>
        </div>
      </header>

      <section className="av-exp-hero" aria-labelledby="av-exp-hero-title">
        <div className="av-exp-hero__inner">
          <p className="av-exp-kicker">
            <i aria-hidden="true" />
            Interactive business experience
          </p>
          <h1 id="av-exp-hero-title" className="av-exp-hero__title">
            Walk through a real business, before you sign up.
          </h1>
          <p className="av-exp-hero__lede">
            This is a worked example, not a demo video. Explore a connected fictional business —
            Northstar Consulting — and follow one thread from a customer, through the work and the
            people delivering it, to the money it moves.
          </p>
          <div className="av-exp-hero__facts">
            <div className="av-exp-fact">
              <span className="av-exp-fact__label">Business</span>
              <span className="av-exp-fact__value">{BUSINESS.name}</span>
            </div>
            <div className="av-exp-fact">
              <span className="av-exp-fact__label">Focus customer</span>
              <span className="av-exp-fact__value">{customer.name}</span>
            </div>
            <div className="av-exp-fact">
              <span className="av-exp-fact__label">Live engagement</span>
              <span className="av-exp-fact__value">{formatMoneyShort(summary.contracted)}</span>
            </div>
            <div className="av-exp-fact">
              <span className="av-exp-fact__label">Period</span>
              <span className="av-exp-fact__value">{BUSINESS.period}</span>
            </div>
          </div>
        </div>
      </section>

      <div className="av-exp-shell">
        <div className="av-exp-stages" role="tablist" aria-label="Business experience stages">
          {STAGES.map((item, index) => (
            <button
              key={item.id}
              ref={(node) => {
                stageTabRefs.current[index] = node
              }}
              id={`av-exp-tab-${item.id}`}
              type="button"
              role="tab"
              aria-selected={stageIndex === index}
              aria-controls="av-exp-panel"
              tabIndex={stageIndex === index ? 0 : -1}
              className="av-exp-stage"
              data-active={stageIndex === index}
              data-done={index < stageIndex}
              onClick={() => setStageIndex(index)}
              onKeyDown={(event) => handleStageKeyDown(event, index)}
            >
              <span className="av-exp-stage__num">0{index + 1}</span>
              {item.label}
            </button>
          ))}
        </div>

        <div
          id="av-exp-panel"
          ref={panelRef}
          className="av-exp-panel"
          role="tabpanel"
          aria-labelledby={`av-exp-tab-${stage.id}`}
          tabIndex={-1}
        >
          <div className="av-exp-panel__head">
            <p className="av-exp-panel__eyebrow">
              {stage.label} · step {stageIndex + 1} of {STAGES.length}
            </p>
            <h2 className="av-exp-panel__title">{stage.title}</h2>
            <p className="av-exp-panel__lede">{stage.lede}</p>
          </div>

          {stage.id === 'overview' && (
            <OverviewStage onGoToCustomer={goToCustomer} onGoToStage={goToStage} />
          )}

          {stage.id === 'customer' && (
            <CustomerStage
              selectedCustomer={customer.id}
              onSelectCustomer={goToCustomer}
              onGoToProject={goToProject}
            />
          )}

          {stage.id === 'project' && (
            <ProjectStage
              projectId={project.id}
              onSelectProject={goToProject}
              onGoToStage={goToStage}
            />
          )}

          {stage.id === 'tasks' && (
            <TasksStage projectId={project.id} onGoToStage={goToStage} />
          )}

          {stage.id === 'finance' && (
            <FinanceStage projectId={project.id} summary={summary} onGoToStage={goToStage} />
          )}

          {stage.id === 'understanding' && (
            <UnderstandingStage
              alerts={alerts}
              action={action}
              onGoToStage={goToStage}
              onGoToProject={goToProject}
            />
          )}

          <div className="av-exp-nav">
            <button
              type="button"
              className="av-exp-nav__btn"
              onClick={() => {
                setStageIndex((value) => Math.max(0, value - 1))
                panelRef.current?.focus()
              }}
              disabled={stageIndex === 0}
            >
              <ArrowLeft size={16} />
              Back
            </button>
            <button
              type="button"
              className="av-exp-nav__btn av-exp-nav__btn--primary"
              onClick={() => {
                setStageIndex((value) => Math.min(STAGES.length - 1, value + 1))
                panelRef.current?.focus()
              }}
              disabled={stageIndex === STAGES.length - 1}
            >
              Next
              <ArrowRight size={16} />
            </button>
          </div>
        </div>

        <section className="av-exp-close" aria-labelledby="av-exp-close-title">
          <h2 id="av-exp-close-title">This is what a connected business looks like.</h2>
          <p>
            Northstar Consulting is fictional, but the connections are real Avenize capabilities:
            a customer, the work it created, the people accountable for it, and the money that
            follows — in one operating picture. Bring your own business into Avenize and see your
            version of it.
          </p>
          <div className="av-exp-close__actions">
            <Link to="/signup" className="av-exp-btn av-exp-btn--primary">
              Start with Avenize
              <ArrowRight size={17} />
            </Link>
            <Link to="/pricing" className="av-exp-btn av-exp-btn--ghost">
              See pricing
            </Link>
          </div>
        </section>
        <p className="av-exp-disclaimer">
          Northstar Consulting and every person, customer and figure shown here are fictional and
          created for demonstration. No real customer data is displayed, and this page reads and
          writes nothing in your account.
        </p>
      </div>
    </div>
  )
}

/* ------------------------------------------------------------------ */
/* Stage: Overview                                                     */
/* ------------------------------------------------------------------ */

function OverviewStage({
  onGoToCustomer,
  onGoToStage,
}: {
  onGoToCustomer: (id: string) => void
  onGoToStage: (id: StageId) => void
}) {
  return (
    <div className="av-exp-grid av-exp-grid--split">
      <div className="av-exp-card">
        <div className="av-exp-card__head">
          <h3 className="av-exp-card__title">Today at Northstar</h3>
          <span className="av-exp-card__meta">{BUSINESS.tagline}</span>
        </div>
        <div className="av-exp-rows">
          <div className="av-exp-row">
            <p className="av-exp-row__label">Active customers</p>
            <p className="av-exp-row__value">{CUSTOMERS.length}</p>
          </div>
          <div className="av-exp-row">
            <p className="av-exp-row__label">Live opportunities</p>
            <p className="av-exp-row__value">{DEALS.filter((deal) => deal.stage !== 'Won').length}</p>
          </div>
          <div className="av-exp-row">
            <p className="av-exp-row__label">Projects in flight</p>
            <p className="av-exp-row__value">{PROJECTS.length}</p>
          </div>
          <div className="av-exp-row">
            <p className="av-exp-row__label">Team</p>
            <p className="av-exp-row__value">{STAFF.length} people</p>
          </div>
          <div className="av-exp-row">
            <p className="av-exp-row__label">Contracted this quarter</p>
            <p className="av-exp-row__value">
              {formatMoney(DEALS.reduce((sum, deal) => sum + deal.value, 0))}
            </p>
          </div>
        </div>
        <div className="av-exp-thread">
          <span className="av-exp-thread__step">
            <Users size={14} /> Customer
          </span>
          <ChevronRight size={14} className="av-exp-thread__arrow" aria-hidden="true" />
          <span className="av-exp-thread__step">
            <BriefcaseBusiness size={14} /> Work
          </span>
          <ChevronRight size={14} className="av-exp-thread__arrow" aria-hidden="true" />
          <span className="av-exp-thread__step">
            <UserRound size={14} /> People
          </span>
          <ChevronRight size={14} className="av-exp-thread__arrow" aria-hidden="true" />
          <span className="av-exp-thread__step">
            <TrendingUp size={14} /> Money
          </span>
        </div>
      </div>

      <div className="av-exp-card">
        <div className="av-exp-card__head">
          <h3 className="av-exp-card__title">Start with a customer</h3>
          <span className="av-exp-card__meta">Pick one to follow</span>
        </div>
        {CUSTOMERS.map((item) => (
          <button
            key={item.id}
            type="button"
            className="av-exp-object"
            onClick={() => onGoToCustomer(item.id)}
          >
            <span className="av-exp-object__head">
              <span className="av-exp-object__title">{item.name}</span>
              <span className="av-exp-object__metric">{item.valueLabel}</span>
            </span>
            <p className="av-exp-object__sub">
              {item.industry} · {item.status} · owner {item.owner}
            </p>
          </button>
        ))}
        <button
          type="button"
          className="av-exp-jump"
          style={{ marginTop: 'var(--av-space-4)' }}
          onClick={() => onGoToStage('understanding')}
        >
          Skip to what needs attention
          <ArrowRight size={14} />
        </button>
      </div>
    </div>
  )
}

/* ------------------------------------------------------------------ */
/* Stage: Customer                                                     */
/* ------------------------------------------------------------------ */

function CustomerStage({
  selectedCustomer,
  onSelectCustomer,
  onGoToProject,
}: {
  selectedCustomer: string
  onSelectCustomer: (id: string) => void
  onGoToProject: (id: string) => void
}) {
  const customer = getCustomer(selectedCustomer) ?? CUSTOMERS[0]
  const projects = projectsForCustomer(customer.id)
  const deals = DEALS.filter(
    (deal) => projects.some((project) => project.dealId === deal.id) || customer.id === 'brightwave',
  )

  return (
    <div className="av-exp-grid av-exp-grid--split">
      <div className="av-exp-card">
        <div className="av-exp-card__head">
          <h3 className="av-exp-card__title">{customer.name}</h3>
          <ToneTag tone={customer.status === 'Active customer' ? 'positive' : 'neutral'}>
            {customer.status}
          </ToneTag>
        </div>
        <div className="av-exp-rows">
          <div className="av-exp-row">
            <p className="av-exp-row__label">Industry</p>
            <p className="av-exp-row__value">{customer.industry}</p>
          </div>
          <div className="av-exp-row">
            <p className="av-exp-row__label">Customer since</p>
            <p className="av-exp-row__value">{customer.since}</p>
          </div>
          <div className="av-exp-row">
            <p className="av-exp-row__label">Account owner</p>
            <p className="av-exp-row__value">{customer.owner}</p>
          </div>
          <div className="av-exp-row">
            <p className="av-exp-row__label">Primary contact</p>
            <p className="av-exp-row__value">{customer.contact}</p>
          </div>
          <div className="av-exp-row">
            <p className="av-exp-row__label">Relationship value</p>
            <p className="av-exp-row__value">{customer.valueLabel}</p>
          </div>
        </div>

        <h4 className="av-exp-card__title" style={{ marginTop: 'var(--av-space-5)' }}>
          Connected work
        </h4>
        {projects.length ? (
          projects.map((item) => (
            <button
              key={item.id}
              type="button"
              className="av-exp-object"
              onClick={() => onGoToProject(item.id)}
            >
              <span className="av-exp-object__head">
                <span className="av-exp-object__title">{item.name}</span>
                <ToneTag tone={item.state === 'On track' ? 'positive' : 'attention'}>
                  {item.state}
                </ToneTag>
              </span>
              <p className="av-exp-object__sub">
                {item.progress}% complete · owner {item.owner} · due {item.due}
              </p>
            </button>
          ))
        ) : (
          <p className="av-exp-object__sub">
            No project yet — this customer has an open opportunity below.
          </p>
        )}
      </div>

      <div className="av-exp-card">
        <div className="av-exp-card__head">
          <h3 className="av-exp-card__title">Opportunities</h3>
          <span className="av-exp-card__meta">Owner · stage · value</span>
        </div>
        {deals.map((deal) => (
          <div key={deal.id} className="av-exp-object" style={{ cursor: 'default' }}>
            <span className="av-exp-object__head">
              <span className="av-exp-object__title">{deal.name}</span>
              <span className="av-exp-object__metric">{formatMoney(deal.value)}</span>
            </span>
            <p className="av-exp-object__sub">
              <ToneTag tone={deal.stage === 'Won' ? 'positive' : 'neutral'}>{deal.stage}</ToneTag>{' '}
              {deal.owner} · expected {deal.expectedClose}
            </p>
            <p className="av-exp-object__sub">Next: {deal.nextStep}</p>
          </div>
        ))}

        <h4 className="av-exp-card__title" style={{ marginTop: 'var(--av-space-5)' }}>
          Switch customer
        </h4>
        {CUSTOMERS.map((item) => (
          <button
            key={item.id}
            type="button"
            className="av-exp-object"
            data-active={item.id === customer.id}
            aria-pressed={item.id === customer.id}
            onClick={() => onSelectCustomer(item.id)}
          >
            <span className="av-exp-object__head">
              <span className="av-exp-object__title">{item.name}</span>
              <span className="av-exp-object__metric">{item.status}</span>
            </span>
          </button>
        ))}
      </div>
    </div>
  )
}

/* ------------------------------------------------------------------ */
/* Stage: Project                                                      */
/* ------------------------------------------------------------------ */

function ProjectStage({
  projectId,
  onSelectProject,
  onGoToStage,
}: {
  projectId: string
  onSelectProject: (id: string) => void
  onGoToStage: (id: StageId) => void
}) {
  const project = PROJECTS.find((item) => item.id === projectId) ?? PROJECTS[0]
  const deal = dealForProject(project.id)
  const customer = getCustomer(project.customerId)

  return (
    <div className="av-exp-grid av-exp-grid--split">
      <div className="av-exp-card">
        <div className="av-exp-card__head">
          <h3 className="av-exp-card__title">{project.name}</h3>
          <ToneTag tone={project.state === 'On track' ? 'positive' : 'attention'}>
            {project.state}
          </ToneTag>
        </div>
        <div className="av-exp-rows">
          <div className="av-exp-row">
            <p className="av-exp-row__label">Customer</p>
            <p className="av-exp-row__value">{customer?.name}</p>
          </div>
          <div className="av-exp-row">
            <p className="av-exp-row__label">Opened from deal</p>
            <p className="av-exp-row__value">{deal?.name ?? '—'}</p>
          </div>
          <div className="av-exp-row">
            <p className="av-exp-row__label">Delivery owner</p>
            <p className="av-exp-row__value">{project.owner}</p>
          </div>
          <div className="av-exp-row">
            <p className="av-exp-row__label">Timeline</p>
            <p className="av-exp-row__value">
              {project.start} → {project.due}
            </p>
          </div>
        </div>

        <div style={{ marginTop: 'var(--av-space-5)' }}>
          <div className="av-exp-card__head">
            <h4 className="av-exp-card__title">Progress</h4>
            <span className="av-exp-card__meta">{project.progress}%</span>
          </div>
          <Progress value={project.progress} tone={project.state === 'On track' ? 'neutral' : 'attention'} />
        </div>

        <ul className="av-exp-milestones">
          {project.milestones.map((milestone) => (
            <li key={milestone.id} className="av-exp-milestone" data-state={milestone.state}>
              <span className="av-exp-milestone__dot" aria-hidden="true">
                {milestone.state === 'done' ? (
                  <Check size={12} />
                ) : milestone.state === 'risk' ? (
                  <CircleAlert size={12} />
                ) : (
                  <Flag size={11} />
                )}
              </span>
              <span className="av-exp-milestone__name">{milestone.name}</span>
              <span className="av-exp-milestone__meta">
                {milestone.state === 'risk' ? 'At risk · ' : milestone.state === 'done' ? 'Done · ' : ''}
                due {milestone.due}
              </span>
            </li>
          ))}
        </ul>
      </div>

      <div className="av-exp-card">
        <div className="av-exp-card__head">
          <h3 className="av-exp-card__title">Why this project</h3>
          <span className="av-exp-card__meta">Traceable back to the customer</span>
        </div>
        <div className="av-exp-thread">
          <span className="av-exp-thread__step">
            <Users size={14} /> {customer?.name}
          </span>
          <ChevronRight size={14} className="av-exp-thread__arrow" aria-hidden="true" />
          <span className="av-exp-thread__step">
            <FileText size={14} /> {deal?.stage} deal
          </span>
          <ChevronRight size={14} className="av-exp-thread__arrow" aria-hidden="true" />
          <span className="av-exp-thread__step">
            <BriefcaseBusiness size={14} /> {project.name}
          </span>
        </div>

        <h4 className="av-exp-card__title" style={{ marginTop: 'var(--av-space-5)' }}>
          Other projects
        </h4>
        {PROJECTS.map((item) => (
          <button
            key={item.id}
            type="button"
            className="av-exp-object"
            data-active={item.id === project.id}
            aria-pressed={item.id === project.id}
            onClick={() => onSelectProject(item.id)}
          >
            <span className="av-exp-object__head">
              <span className="av-exp-object__title">{item.name}</span>
              <span className="av-exp-object__metric">{item.progress}%</span>
            </span>
            <p className="av-exp-object__sub">
              {getCustomer(item.customerId)?.name} · {item.state}
            </p>
          </button>
        ))}

        <button
          type="button"
          className="av-exp-jump"
          style={{ marginTop: 'var(--av-space-4)' }}
          onClick={() => onGoToStage('tasks')}
        >
          See who is doing the work
          <ArrowRight size={14} />
        </button>
      </div>
    </div>
  )
}

/* ------------------------------------------------------------------ */
/* Stage: Tasks + people                                               */
/* ------------------------------------------------------------------ */

function TasksStage({
  projectId,
  onGoToStage,
}: {
  projectId: string
  onGoToStage: (id: StageId) => void
}) {
  const project = PROJECTS.find((item) => item.id === projectId) ?? PROJECTS[0]
  const tasks = tasksForProject(project.id)
  const blocker = blockingTask(project.id)
  const blockerOwner = blocker ? getStaff(blocker.ownerId) : undefined

  return (
    <div className="av-exp-grid av-exp-grid--split">
      <div className="av-exp-card">
        <div className="av-exp-card__head">
          <h3 className="av-exp-card__title">Tasks on {project.name}</h3>
          <span className="av-exp-card__meta">
            {tasks.filter((task) => task.status !== 'Done').length} open
          </span>
        </div>
        <ul className="av-exp-tasks">
          {tasks.map((task) => {
            const owner = getStaff(task.ownerId)
            const tone: Tone =
              task.status === 'Blocked' ? 'attention' : task.status === 'Done' ? 'positive' : 'neutral'
            return (
              <li key={task.id} className="av-exp-task">
                <div>
                  <div className="av-exp-task__name">{task.name}</div>
                  <div className="av-exp-task__meta">
                    <span className="av-exp-owner">
                      <span className="av-exp-avatar" aria-hidden="true">
                        {owner?.initials}
                      </span>
                      {owner?.name}
                    </span>
                    <span>
                      <CalendarClock size={12} aria-hidden="true" /> {task.due}
                    </span>
                  </div>
                </div>
                <ToneTag tone={task.status === 'Blocked' ? 'danger' : tone}>
                  {task.status === 'Blocked' ? 'Blocked' : task.status}
                </ToneTag>
              </li>
            )
          })}
        </ul>

        {blocker && (
          <div className="av-exp-alert" data-tone="attention" style={{ marginTop: 'var(--av-space-4)' }}>
            <div>
              <div className="av-exp-alert__title">The reason this project is off plan</div>
              <p className="av-exp-alert__detail">
                “{blocker.name}” is blocked and owned by {blockerOwner?.name}. The blocked task holds
                the at-risk milestone, which in turn holds an invoice. Avenize keeps that chain
                visible instead of leaving it in someone’s inbox.
              </p>
            </div>
          </div>
        )}
      </div>

      <div className="av-exp-card">
        <div className="av-exp-card__head">
          <h3 className="av-exp-card__title">Who owns the work</h3>
          <span className="av-exp-card__meta">Owner · load · focus</span>
        </div>
        {STAFF.map((member) => {
          const openTasks = tasksForStaff(member.id).filter((task) => task.status !== 'Done').length
          return (
            <div key={member.id} className="av-exp-load">
              <div className="av-exp-load__head">
                <span className="av-exp-owner">
                  <span className="av-exp-avatar" aria-hidden="true">
                    {member.initials}
                  </span>
                  <span>
                    {member.name}
                    <span className="av-exp-load__role"> · {member.role}</span>
                  </span>
                </span>
                <ToneTag tone={member.tone}>{member.load}% load</ToneTag>
              </div>
              <div className="av-exp-load__role">
                {openTasks} open task{openTasks === 1 ? '' : 's'} · focus: {member.focus}
              </div>
              <Progress value={member.load} tone={member.tone === 'attention' ? 'attention' : 'neutral'} />
            </div>
          )
        })}
        <button
          type="button"
          className="av-exp-jump"
          style={{ marginTop: 'var(--av-space-4)' }}
          onClick={() => onGoToStage('finance')}
        >
          Follow it into the money
          <ArrowRight size={14} />
        </button>
      </div>
    </div>
  )
}

/* ------------------------------------------------------------------ */
/* Stage: Finance                                                      */
/* ------------------------------------------------------------------ */

function FinanceStage({
  projectId,
  summary,
  onGoToStage,
}: {
  projectId: string
  summary: ReturnType<typeof moneySummaryForProject>
  onGoToStage: (id: StageId) => void
}) {
  const project = PROJECTS.find((item) => item.id === projectId) ?? PROJECTS[0]
  const invoices = invoicesForProject(project.id)

  return (
    <div>
      <div className="av-exp-kpis">
        <div className="av-exp-kpi">
          <span className="av-exp-kpi__label">Contracted</span>
          <span className="av-exp-kpi__value">{formatMoney(summary.contracted)}</span>
        </div>
        <div className="av-exp-kpi">
          <span className="av-exp-kpi__label">Invoiced</span>
          <span className="av-exp-kpi__value">{formatMoney(summary.invoiced)}</span>
        </div>
        <div className="av-exp-kpi" data-tone="positive">
          <span className="av-exp-kpi__label">Paid</span>
          <span className="av-exp-kpi__value">{formatMoney(summary.paid)}</span>
        </div>
        <div className="av-exp-kpi" data-tone="attention">
          <span className="av-exp-kpi__label">Overdue</span>
          <span className="av-exp-kpi__value">{formatMoney(summary.overdue)}</span>
        </div>
      </div>

      <div className="av-exp-grid av-exp-grid--split" style={{ marginTop: 'var(--av-space-5)' }}>
        <div className="av-exp-card">
          <div className="av-exp-card__head">
            <h3 className="av-exp-card__title">Invoices for {project.name}</h3>
            <span className="av-exp-card__meta">Each traces to this project</span>
          </div>
          <table className="av-exp-table">
            <caption>Invoice status for the selected project</caption>
            <thead>
              <tr>
                <th scope="col">Invoice</th>
                <th scope="col" className="av-exp-table__hide-sm">
                  Issued
                </th>
                <th scope="col" className="av-exp-table__num">
                  Amount
                </th>
                <th scope="col">Status</th>
              </tr>
            </thead>
            <tbody>
              {invoices.map((invoice) => (
                <tr key={invoice.id}>
                  <td>
                    {invoice.number}
                    <span className="av-exp-load__role"> · due {invoice.due}</span>
                  </td>
                  <td className="av-exp-table__hide-sm">{invoice.issued}</td>
                  <td className="av-exp-table__num">{formatMoney(invoiceTotal(invoice))}</td>
                  <td>
                    <ToneTag tone={invoice.tone}>{invoice.status}</ToneTag>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>

          <div className="av-exp-rows" style={{ marginTop: 'var(--av-space-5)' }}>
            <div className="av-exp-row">
              <p className="av-exp-row__label">Cost to deliver</p>
              <p className="av-exp-row__value">{formatMoney(summary.costToDeliver)}</p>
            </div>
            <div className="av-exp-row">
              <p className="av-exp-row__label">Expected margin</p>
              <p className="av-exp-row__value">{summary.marginPct}%</p>
            </div>
            <div className="av-exp-row">
              <p className="av-exp-row__label">Outstanding</p>
              <p className="av-exp-row__value">{formatMoney(summary.outstanding)}</p>
            </div>
          </div>
        </div>

        <div className="av-exp-card">
          <div className="av-exp-card__head">
            <h3 className="av-exp-card__title">Cash, in and out</h3>
            <span className="av-exp-card__meta">Last five months</span>
          </div>
          <ul className="av-exp-bars" aria-label="Monthly cash inflow and outflow">
            {CASH_TREND.map((point) => (
              <li key={point.month} className="av-exp-bar">
                <div className="av-exp-bar__stack">
                  <div
                    className="av-exp-bar__in"
                    style={{ height: `${Math.round((point.inflow / MAX_CASH) * 100)}%` }}
                    title={`${point.month} inflow ${formatMoney(point.inflow)}`}
                  />
                  <div
                    className="av-exp-bar__out"
                    style={{ height: `${Math.round((point.outflow / MAX_CASH) * 100)}%` }}
                    title={`${point.month} outflow ${formatMoney(point.outflow)}`}
                  />
                </div>
                <span className="av-exp-bar__label">{point.month}</span>
              </li>
            ))}
          </ul>
          <div className="av-exp-legend">
            <span>
              <i aria-hidden="true" /> Inflow
            </span>
            <span>
              <i aria-hidden="true" data-kind="out" /> Outflow
            </span>
          </div>
          <div className="av-exp-thread" style={{ marginTop: 'var(--av-space-5)' }}>
            <span className="av-exp-thread__step">
              <BriefcaseBusiness size={14} /> {project.name}
            </span>
            <ChevronRight size={14} className="av-exp-thread__arrow" aria-hidden="true" />
            <span className="av-exp-thread__step">
              <FileText size={14} /> Invoices
            </span>
            <ChevronRight size={14} className="av-exp-thread__arrow" aria-hidden="true" />
            <span className="av-exp-thread__step">
              <TrendingUp size={14} /> Cash position
            </span>
          </div>
          <button
            type="button"
            className="av-exp-jump"
            style={{ marginTop: 'var(--av-space-4)' }}
            onClick={() => onGoToStage('understanding')}
          >
            See the whole picture
            <ArrowRight size={14} />
          </button>
        </div>
      </div>
    </div>
  )
}

/* ------------------------------------------------------------------ */
/* Stage: Understanding                                                */
/* ------------------------------------------------------------------ */

function UnderstandingStage({
  alerts,
  action,
  onGoToStage,
  onGoToProject,
}: {
  alerts: ReturnType<typeof attentionItems>
  action: ReturnType<typeof nextBestAction>
  onGoToStage: (id: StageId) => void
  onGoToProject: (id: string) => void
}) {
  return (
    <div className="av-exp-grid av-exp-grid--split">
      <div className="av-exp-card">
        <div className="av-exp-card__head">
          <h3 className="av-exp-card__title">What needs attention</h3>
          <span className="av-exp-card__meta">{alerts.length} signals</span>
        </div>
        <ul className="av-exp-alerts">
          {alerts.map((item) => (
            <li key={item.id} className="av-exp-alert" data-tone={item.tone}>
              <div>
                <div className="av-exp-alert__title">
                  {item.tone === 'attention' ? (
                    <CircleAlert size={14} aria-hidden="true" />
                  ) : (
                    <Info size={14} aria-hidden="true" />
                  )}
                  {item.title}
                </div>
                <p className="av-exp-alert__detail">{item.detail}</p>
              </div>
              <button
                type="button"
                className="av-exp-jump"
                onClick={() => onGoToStage(item.relatesTo)}
              >
                See the evidence
                <ChevronRight size={14} />
              </button>
            </li>
          ))}
        </ul>
      </div>

      <div>
        <div className="av-exp-action">
          <span className="av-exp-action__label">
            <Sparkles size={14} /> Suggested next action
          </span>
          <h3 className="av-exp-action__title">{action.title}</h3>
          <p className="av-exp-action__reason">{action.reason}</p>
          <div className="av-exp-action__meta">
            <div>
              <b>Owner</b>
              <span>{action.owner}</span>
            </div>
            <div>
              <b>Due</b>
              <span>{action.due}</span>
            </div>
            <div>
              <b>Why now</b>
              <span>Holds work and money</span>
            </div>
          </div>
        </div>

        <div className="av-exp-card" style={{ marginTop: 'var(--av-space-5)' }}>
          <div className="av-exp-card__head">
            <h3 className="av-exp-card__title">The thread, end to end</h3>
            <span className="av-exp-card__meta">One connected story</span>
          </div>
          <div className="av-exp-rows">
            <div className="av-exp-row">
              <p className="av-exp-row__label">
                <Users size={13} aria-hidden="true" /> Customer
              </p>
              <p className="av-exp-row__value">Acme Industries</p>
            </div>
            <div className="av-exp-row">
              <p className="av-exp-row__label">
                <BriefcaseBusiness size={13} aria-hidden="true" /> Work
              </p>
              <p className="av-exp-row__value">ERP rollout — phase 2</p>
            </div>
            <div className="av-exp-row">
              <p className="av-exp-row__label">
                <ListChecks size={13} aria-hidden="true" /> Blocker
              </p>
              <p className="av-exp-row__value">Data-migration cutover</p>
            </div>
            <div className="av-exp-row">
              <p className="av-exp-row__label">
                <Clock size={13} aria-hidden="true" /> Money at stake
              </p>
              <p className="av-exp-row__value">{formatMoney(1440000)} overdue</p>
            </div>
            <div className="av-exp-row">
              <p className="av-exp-row__label">
                <CircleCheck size={13} aria-hidden="true" /> Next move
              </p>
              <p className="av-exp-row__value">{action.title}</p>
            </div>
          </div>
          <button
            type="button"
            className="av-exp-jump"
            style={{ marginTop: 'var(--av-space-4)' }}
            onClick={() => onGoToProject('acme-rollout')}
          >
            Re-open the project
            <ArrowRight size={14} />
          </button>
        </div>
      </div>
    </div>
  )
}
