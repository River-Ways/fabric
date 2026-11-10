/**
 * Northstar Consulting — synthetic demonstration dataset.
 *
 * This is the data behind the public interactive experience at /experience. It
 * is a fixed, hand-authored scenario that shows how Avenize connects a
 * customer, the work, the people and the money. It is deliberately:
 *
 *   - isolated: no Supabase client, no network, no production table, no
 *     customer record. Every value below is invented for demonstration.
 *   - read-only: nothing here is written anywhere, so it can never leak into a
 *     real tenant or a real customer workflow.
 *   - honest: it is a worked example of Avenize's real capabilities, not a
 *     claim about a real business.
 *
 * The helper functions at the bottom are the relationship model the page
 * renders; they are pure so the connections are unit-tested rather than
 * asserted by eye.
 */

export type StageId =
  | 'overview'
  | 'customer'
  | 'project'
  | 'tasks'
  | 'finance'
  | 'understanding'

export type Tone = 'positive' | 'attention' | 'neutral'

export interface Business {
  name: string
  kind: string
  tagline: string
  location: string
  period: string
}

export interface Customer {
  id: string
  name: string
  industry: string
  since: string
  owner: string
  contact: string
  status: 'Active customer' | 'Prospect'
  valueLabel: string
}

export interface Deal {
  id: string
  name: string
  stage: 'Qualified' | 'Proposal' | 'Negotiation' | 'Won'
  value: number
  owner: string
  expectedClose: string
  nextStep: string
}

export interface Milestone {
  id: string
  name: string
  state: 'done' | 'active' | 'risk' | 'planned'
  due: string
  progress: number
}

export interface Project {
  id: string
  name: string
  customerId: string
  dealId: string
  owner: string
  state: 'On track' | 'Needs attention'
  start: string
  due: string
  progress: number
  milestones: Milestone[]
}

export interface StaffMember {
  id: string
  name: string
  role: string
  initials: string
  focus: string
  load: number
  tone: Tone
}

export interface Task {
  id: string
  name: string
  projectId: string
  ownerId: string
  due: string
  status: 'Todo' | 'In progress' | 'Blocked' | 'Done'
  priority: 'High' | 'Normal'
}

export interface InvoiceLine {
  label: string
  amount: number
}

export interface Invoice {
  id: string
  number: string
  customerId: string
  projectId: string
  status: 'Draft' | 'Sent' | 'Part paid' | 'Paid' | 'Overdue'
  issued: string
  due: string
  lines: InvoiceLine[]
  paid: number
  tone: Tone
}

export interface CashPoint {
  month: string
  inflow: number
  outflow: number
}

export interface MoneySummary {
  contracted: number
  invoiced: number
  paid: number
  outstanding: number
  overdue: number
  overdueDays: number
  costToDeliver: number
  marginPct: number
}

export interface AttentionItem {
  id: string
  title: string
  detail: string
  tone: Tone
  relatesTo: StageId
}

export interface NextAction {
  title: string
  owner: string
  due: string
  reason: string
  relatesTo: StageId
}

export interface StageMeta {
  id: StageId
  index: number
  label: string
  title: string
  lede: string
}

export const CURRENCY = '₦'

export const BUSINESS: Business = {
  name: 'Northstar Consulting',
  kind: 'Consulting',
  tagline: 'Business process and systems consulting',
  location: 'Lagos, Nigeria',
  period: 'November 2026',
}

export const CUSTOMERS: Customer[] = [
  {
    id: 'acme',
    name: 'Acme Industries',
    industry: 'Manufacturing',
    since: 'March 2024',
    owner: 'Amara Okafor',
    contact: 'Daniel Eze · Operations Director',
    status: 'Active customer',
    valueLabel: '₦18.6m lifetime',
  },
  {
    id: 'brightwave',
    name: 'Brightwave Retail',
    industry: 'Retail',
    since: 'July 2025',
    owner: 'Tunde Balogun',
    contact: 'Ngozi Umeh · Managing Director',
    status: 'Prospect',
    valueLabel: '₦6.2m proposal',
  },
  {
    id: 'harbor',
    name: 'Harbor Logistics',
    industry: 'Logistics',
    since: 'January 2026',
    owner: 'Amara Okafor',
    contact: 'Peter Adeyemi · Head of Ops',
    status: 'Prospect',
    valueLabel: '₦4.8m proposal',
  },
]

export const DEALS: Deal[] = [
  {
    id: 'acme-erp',
    name: 'Acme — ERP rollout phase 2',
    stage: 'Won',
    value: 2400000,
    owner: 'Amara Okafor',
    expectedClose: 'Closed 02 Oct 2026',
    nextStep: 'Delivery in progress',
  },
  {
    id: 'brightwave-cx',
    name: 'Brightwave — customer experience review',
    stage: 'Proposal',
    value: 6200000,
    owner: 'Tunde Balogun',
    expectedClose: '28 Nov 2026',
    nextStep: 'Send revised proposal',
  },
  {
    id: 'harbor-ops',
    name: 'Harbor — operations diagnostic',
    stage: 'Negotiation',
    value: 4800000,
    owner: 'Amara Okafor',
    expectedClose: '05 Dec 2026',
    nextStep: 'Confirm scope with Peter',
  },
]

export const PROJECTS: Project[] = [
  {
    id: 'acme-rollout',
    name: 'Acme ERP rollout — phase 2',
    customerId: 'acme',
    dealId: 'acme-erp',
    owner: 'Amara Okafor',
    state: 'Needs attention',
    start: '06 Oct 2026',
    due: '18 Dec 2026',
    progress: 62,
    milestones: [
      { id: 'm1', name: 'Discovery & process mapping', state: 'done', due: '17 Oct 2026', progress: 100 },
      { id: 'm2', name: 'Systems configuration', state: 'done', due: '31 Oct 2026', progress: 100 },
      { id: 'm3', name: 'Data migration & testing', state: 'risk', due: '22 Nov 2026', progress: 40 },
      { id: 'm4', name: 'Go-live & handover', state: 'planned', due: '18 Dec 2026', progress: 0 },
    ],
  },
  {
    id: 'brightwave-review',
    name: 'Brightwave CX review',
    customerId: 'brightwave',
    dealId: 'brightwave-cx',
    owner: 'Tunde Balogun',
    state: 'On track',
    start: '20 Nov 2026',
    due: '30 Jan 2027',
    progress: 8,
    milestones: [
      { id: 'b1', name: 'Scoping workshop', state: 'planned', due: '28 Nov 2026', progress: 0 },
      { id: 'b2', name: 'Customer journey mapping', state: 'planned', due: '19 Dec 2026', progress: 0 },
    ],
  },
]

export const STAFF: StaffMember[] = [
  {
    id: 'amara',
    name: 'Amara Okafor',
    role: 'Delivery lead',
    initials: 'AO',
    focus: 'Acme rollout',
    load: 72,
    tone: 'attention',
  },
  {
    id: 'tunde',
    name: 'Tunde Balogun',
    role: 'Sales lead',
    initials: 'TB',
    focus: 'Brightwave proposal',
    load: 48,
    tone: 'neutral',
  },
  {
    id: 'zainab',
    name: 'Zainab Yusuf',
    role: 'Consultant',
    initials: 'ZY',
    focus: 'Data migration',
    load: 88,
    tone: 'attention',
  },
  {
    id: 'emeka',
    name: 'Emeka Nwosu',
    role: 'Finance',
    initials: 'EN',
    focus: 'Acme invoice',
    load: 35,
    tone: 'positive',
  },
]

export const TASKS: Task[] = [
  {
    id: 't1',
    name: 'Reconcile migrated customer records',
    projectId: 'acme-rollout',
    ownerId: 'zainab',
    due: 'Due today',
    status: 'In progress',
    priority: 'High',
  },
  {
    id: 't2',
    name: 'Confirm Acme data-migration cutover window',
    projectId: 'acme-rollout',
    ownerId: 'amara',
    due: 'Due tomorrow',
    status: 'Blocked',
    priority: 'High',
  },
  {
    id: 't3',
    name: 'UAT test script sign-off with Acme',
    projectId: 'acme-rollout',
    ownerId: 'zainab',
    due: 'Due in 5 days',
    status: 'Todo',
    priority: 'Normal',
  },
  {
    id: 't4',
    name: 'Send revised Brightwave proposal',
    projectId: 'brightwave-review',
    ownerId: 'tunde',
    due: 'Due in 3 days',
    status: 'Todo',
    priority: 'High',
  },
  {
    id: 't5',
    name: 'Chase outstanding Acme invoice',
    projectId: 'acme-rollout',
    ownerId: 'emeka',
    due: 'Due today',
    status: 'Todo',
    priority: 'High',
  },
  {
    id: 't6',
    name: 'Close out phase-1 lessons in project notes',
    projectId: 'acme-rollout',
    ownerId: 'amara',
    due: 'Done',
    status: 'Done',
    priority: 'Normal',
  },
]

export const INVOICES: Invoice[] = [
  {
    id: 'inv-0412',
    number: 'INV-0412',
    customerId: 'acme',
    projectId: 'acme-rollout',
    status: 'Overdue',
    issued: '05 Oct 2026',
    due: '04 Nov 2026',
    lines: [
      { label: 'Configuration (phase 2)', amount: 960000 },
      { label: 'Data migration', amount: 480000 },
    ],
    paid: 0,
    tone: 'attention',
  },
  {
    id: 'inv-0431',
    number: 'INV-0431',
    customerId: 'acme',
    projectId: 'acme-rollout',
    status: 'Paid',
    issued: '12 Sep 2026',
    due: '12 Oct 2026',
    lines: [{ label: 'Discovery & process mapping', amount: 620000 }],
    paid: 620000,
    tone: 'positive',
  },
  {
    id: 'inv-0448',
    number: 'INV-0448',
    customerId: 'acme',
    projectId: 'acme-rollout',
    status: 'Draft',
    issued: '—',
    due: 'On go-live',
    lines: [{ label: 'Go-live & handover', amount: 340000 }],
    paid: 0,
    tone: 'neutral',
  },
]

export const CASH_TREND: CashPoint[] = [
  { month: 'Jul', inflow: 1_100_000, outflow: 780_000 },
  { month: 'Aug', inflow: 1_350_000, outflow: 820_000 },
  { month: 'Sep', inflow: 1_240_000, outflow: 900_000 },
  { month: 'Oct', inflow: 1_620_000, outflow: 980_000 },
  { month: 'Nov', inflow: 640_000, outflow: 1_050_000 },
]

export const STAGES: StageMeta[] = [
  {
    id: 'overview',
    index: 0,
    label: 'Overview',
    title: 'The whole business in one picture.',
    lede: 'Northstar Consulting is running a live engagement for Acme Industries. Follow one thread — a customer, its project, the people delivering it and the money it moves — to see how Avenize keeps them connected.',
  },
  {
    id: 'customer',
    index: 1,
    label: 'Customer',
    title: 'Where it starts: a customer and an opportunity.',
    lede: 'Acme Industries is an active customer with a won deal behind the current engagement and two live opportunities owned across the team.',
  },
  {
    id: 'project',
    index: 2,
    label: 'Work',
    title: 'The customer’s outcome becomes connected work.',
    lede: 'The won deal opened a project with milestones, an owner and a delivery timeline. Progress is visible against the promise that was made.',
  },
  {
    id: 'tasks',
    index: 3,
    label: 'People',
    title: 'Work has an owner, and ownership is visible.',
    lede: 'Every task carries an owner, a due date and a status. One blocked task explains why the project is off plan — the reason is attached to the work, not buried in a message.',
  },
  {
    id: 'finance',
    index: 4,
    label: 'Money',
    title: 'The work becomes money, and money stays connected.',
    lede: 'Invoices trace back to the customer and the project. An overdue balance and the project’s cash position appear together, so a financial signal never loses its cause.',
  },
  {
    id: 'understanding',
    index: 5,
    label: 'Understanding',
    title: 'Understanding the whole picture — and the next move.',
    lede: 'Avenize brings the signals together: what needs attention, who owns it and what the sensible next action is. This is the value of a connected business.',
  },
]

// ---------------------------------------------------------------------------
// Derived relationship model — pure functions the page renders and the unit
// tests assert. Keeping them here (not inside the component) is what makes the
// "everything is connected" claim checkable rather than decorative.
// ---------------------------------------------------------------------------

export function getCustomer(id: string): Customer | undefined {
  return CUSTOMERS.find((customer) => customer.id === id)
}

export function getProject(id: string): Project | undefined {
  return PROJECTS.find((project) => project.id === id)
}

export function getStaff(id: string): StaffMember | undefined {
  return STAFF.find((member) => member.id === id)
}

export function getDeal(id: string): Deal | undefined {
  return DEALS.find((deal) => deal.id === id)
}

/** Projects belonging to a customer (the customer → work relationship). */
export function projectsForCustomer(customerId: string): Project[] {
  return PROJECTS.filter((project) => project.customerId === customerId)
}

/** The deal a project was opened from (the work → origin relationship). */
export function dealForProject(projectId: string): Deal | undefined {
  const project = getProject(projectId)
  return project ? getDeal(project.dealId) : undefined
}

/** Tasks for a project, ordered by status urgency then due order. */
export function tasksForProject(projectId: string): Task[] {
  const order: Record<Task['status'], number> = {
    Blocked: 0,
    'In progress': 1,
    Todo: 2,
    Done: 3,
  }
  return TASKS.filter((task) => task.projectId === projectId).sort(
    (a, b) => order[a.status] - order[b.status],
  )
}

/** Tasks owned by a staff member across the whole business. */
export function tasksForStaff(staffId: string): Task[] {
  return TASKS.filter((task) => task.ownerId === staffId)
}

/** Invoices issued against a project (the work → money relationship). */
export function invoicesForProject(projectId: string): Invoice[] {
  return INVOICES.filter((invoice) => invoice.projectId === projectId)
}

/** Invoices billed to a customer. */
export function invoicesForCustomer(customerId: string): Invoice[] {
  return INVOICES.filter((invoice) => invoice.customerId === customerId)
}

export function invoiceTotal(invoice: Invoice): number {
  return invoice.lines.reduce((sum, line) => sum + line.amount, 0)
}

/** The milestone that is currently at risk, if any (the "why off plan" link). */
export function atRiskMilestone(projectId: string): Milestone | undefined {
  const project = getProject(projectId)
  return project?.milestones.find((milestone) => milestone.state === 'risk')
}

/** The task blocking a project, if any — the human-readable cause. */
export function blockingTask(projectId: string): Task | undefined {
  return tasksForProject(projectId).find((task) => task.status === 'Blocked')
}

/**
 * Money summary for a project, derived from its invoices — never a hand-typed
 * number that could drift from the invoice rows it summarises.
 */
export function moneySummaryForProject(projectId: string): MoneySummary {
  const project = getProject(projectId)
  const deal = project ? getDeal(project.dealId) : undefined
  const invoices = invoicesForProject(projectId)
  const invoiced = invoices
    .filter((invoice) => invoice.status !== 'Draft')
    .reduce((sum, invoice) => sum + invoiceTotal(invoice), 0)
  const paid = invoices.reduce((sum, invoice) => sum + invoice.paid, 0)
  const overdueInvoices = invoices.filter((invoice) => invoice.status === 'Overdue')
  const overdue = overdueInvoices.reduce((sum, invoice) => sum + invoiceTotal(invoice), 0)
  const contracted = deal?.value ?? invoiced
  const costToDeliver = Math.round(contracted * 0.58)
  const marginPct = contracted > 0 ? Math.round(((contracted - costToDeliver) / contracted) * 100) : 0

  return {
    contracted,
    invoiced,
    paid,
    outstanding: invoiced - paid,
    overdue,
    overdueDays: overdueInvoices.length ? 30 : 0,
    costToDeliver,
    marginPct,
  }
}

/**
 * The business-wide attention list. Every item names the stage it belongs to so
 * the page can take the visitor straight to the evidence for that claim.
 */
export function attentionItems(): AttentionItem[] {
  const risk = atRiskMilestone('acme-rollout')
  const blocker = blockingTask('acme-rollout')
  const summary = moneySummaryForProject('acme-rollout')

  return [
    {
      id: 'a1',
      title: 'A delivery milestone is at risk',
      detail: `${risk?.name ?? 'Data migration'} is 40% complete and due ${risk?.due ?? 'soon'}.`,
      tone: 'attention',
      relatesTo: 'project',
    },
    {
      id: 'a2',
      title: 'One task is blocking the project',
      detail: `${blocker?.name ?? 'A task'} is blocked, owned by Amara Okafor.`,
      tone: 'attention',
      relatesTo: 'tasks',
    },
    {
      id: 'a3',
      title: 'An invoice is overdue',
      detail: `INV-0412 for ${formatMoney(summary.overdue)} is ${summary.overdueDays} days past due.`,
      tone: 'attention',
      relatesTo: 'finance',
    },
    {
      id: 'a4',
      title: 'A new opportunity needs a next step',
      detail: 'Brightwave — customer experience review: send the revised proposal.',
      tone: 'neutral',
      relatesTo: 'customer',
    },
  ]
}

/** The single most sensible next move, with the reason it was chosen. */
export function nextBestAction(): NextAction {
  const blocker = blockingTask('acme-rollout')
  return {
    title: 'Unblock the data-migration cutover',
    owner: 'Amara Okafor',
    due: 'Today',
    reason: `${blocker?.name ?? 'The blocked task'} is holding the at-risk milestone, which is holding the invoice. One conversation moves the work and the money together.`,
    relatesTo: 'tasks',
  }
}

export function formatMoney(amount: number): string {
  return `${CURRENCY}${amount.toLocaleString('en-NG')}`
}

export function formatMoneyShort(amount: number): string {
  if (Math.abs(amount) >= 1_000_000) {
    const value = amount / 1_000_000
    return `${CURRENCY}${value.toFixed(value >= 10 ? 0 : 1)}m`
  }
  if (Math.abs(amount) >= 1_000) {
    return `${CURRENCY}${Math.round(amount / 1_000)}k`
  }
  return `${CURRENCY}${amount}`
}
