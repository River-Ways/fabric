/**
 * Product Explorer — the content behind /experience.
 *
 * This is a REAL-CUSTOMER exploration surface, not a demo. It describes what
 * Avenize genuinely does, which real modules deliver it, and — honestly — what
 * a brand-new workspace looks like before the customer has added anything.
 *
 * Hard rules for this file:
 *   - No fabricated business, customer, person, deal, invoice or metric.
 *   - `modules` must name keys that exist in the real tool catalog
 *     (src/lib/useToolAccess.ts). A unit test enforces that, so a renamed or
 *     removed module cannot leave this page describing something that is gone.
 *   - `dayOne.empty` is the honest empty state the customer will actually see,
 *     not a teaser of invented numbers.
 */

export interface CapabilityArea {
  /** Stable id used for the tab/panel relationship. */
  id: string
  /** Short tab label. */
  label: string
  /** The business question this area answers. */
  question: string
  /** The real problem, stated plainly — no company names, no invented figures. */
  problem: string
  /** What Avenize actually does here. */
  capabilities: Array<{ name: string; detail: string }>
  /** Real module keys that deliver this area. Cross-checked against the catalog. */
  modules: string[]
  /** The honest first-day experience: empty until the customer adds data. */
  dayOne: { title: string; empty: string; firstStep: string }
}

export const CAPABILITY_AREAS: CapabilityArea[] = [
  {
    id: 'work',
    label: 'Running the work',
    question: 'Where does the work actually stand?',
    problem:
      'Work scatters across spreadsheets, chat threads and memory. Nobody can say with confidence what is on track, what is late, and who is blocked.',
    capabilities: [
      { name: 'Dashboard', detail: 'One screen showing what needs your attention today.' },
      { name: 'Projects & Tasks', detail: 'Plan work, assign an owner, and track progress and blockers.' },
      { name: 'Calendar & Meetings', detail: 'Schedule the work and keep the decisions that come out of it.' },
    ],
    modules: ['dashboard', 'projects', 'tasks', 'calendar', 'meetings'],
    dayOne: {
      title: 'Your workspace starts empty — on purpose',
      empty:
        'No tasks or projects yet. When you add your first project, this is where its progress, owners and blockers will appear.',
      firstStep: 'Create your first project and add its tasks.',
    },
  },
  {
    id: 'revenue',
    label: 'Winning customers',
    question: 'Where does revenue actually come from?',
    problem:
      'Leads go cold because nobody follows up. Quotes are sent from personal inboxes, so nobody knows what was promised or what is still open.',
    capabilities: [
      { name: 'CRM', detail: 'Contacts, leads and a pipeline from first contact to close.' },
      { name: 'Quotes', detail: 'Send a price and track whether it was viewed, accepted or expired.' },
      { name: 'Campaigns & Social', detail: 'Reach people and see what brought them in.' },
    ],
    modules: ['crm', 'quotes', 'campaigns', 'social'],
    dayOne: {
      title: 'No customers yet — and nothing invented',
      empty:
        'Avenize will not show you a sample pipeline. Your first contact, deal or quote appears here the moment you add it.',
      firstStep: 'Add your first contact, then a deal for them.',
    },
  },
  {
    id: 'money',
    label: 'Controlling the money',
    question: 'Where does the money go, and what is owed?',
    problem:
      'Invoices go unpaid because nobody is watching. Your cash position is a guess until the accountant closes the month.',
    capabilities: [
      { name: 'Finance', detail: 'Invoices, expenses and revenue in one place.' },
      { name: 'Payments', detail: 'Record what came in and what customers still owe you.' },
      { name: 'Cash Flow & Accounting', detail: 'See the position now and keep proper books.' },
    ],
    modules: ['finance', 'payments', 'cashflow', 'accounting'],
    dayOne: {
      title: 'No invoices yet — your money picture starts when you do',
      empty:
        'Outstanding and overdue totals stay at zero until you raise a real invoice. No placeholder figures, no sample revenue.',
      firstStep: 'Raise your first invoice and Avenize starts tracking what you are owed.',
    },
  },
  {
    id: 'people',
    label: 'People and rules',
    question: 'Who is allowed to do what, and who signs off?',
    problem:
      'Permissions live in people\u2019s heads. Approvals happen in chat and leave no record of who agreed to what.',
    capabilities: [
      { name: 'People', detail: 'Your team, their roles, and what each person can see and do.' },
      { name: 'Approvals', detail: 'Requests routed to the right person, with the decision on the record.' },
      { name: 'Requisitions & Merit', detail: 'Spend requests, and recognising good work.' },
    ],
    modules: ['people', 'approvals', 'requisitions', 'merit'],
    dayOne: {
      title: 'Just you, to begin with',
      empty:
        'You are the only member until you invite someone. Roles and approvals take effect from the first person you add.',
      firstStep: 'Invite a teammate and set their role.',
    },
  },
  {
    id: 'operations',
    label: 'Keeping it running',
    question: 'What happens on its own, and what do you learn?',
    problem:
      'Repetitive work is done by hand. Numbers are only reviewed at month end, when it is already too late to act on them.',
    capabilities: [
      { name: 'Automations', detail: 'Rules that act when something happens — a deal closes, an invoice is overdue.' },
      { name: 'Reports', detail: 'The numbers you care about, without rebuilding a spreadsheet each time.' },
      { name: 'Knowledge & Support', detail: 'How-tos and requests kept in one place.' },
      { name: 'Inventory', detail: 'Stock levels and low-stock alerts.' },
    ],
    modules: ['automations', 'reports', 'knowledge', 'tickets', 'inventory'],
    dayOne: {
      title: 'Nothing runs automatically until you say so',
      empty:
        'No automations and no reports yet. Avenize suggests what is worth setting up based on what you actually use.',
      firstStep: 'Turn on an automation once you have real activity to react to.',
    },
  },
]

/** Every real module key this page claims exists. Verified against the catalog. */
export const EXPLORER_MODULE_KEYS: string[] = Array.from(
  new Set(CAPABILITY_AREAS.flatMap((area) => area.modules)),
)

/** The honest description of what registration actually does. */
export const REGISTRATION_STEPS: Array<{ step: string; detail: string }> = [
  { step: 'Create your account', detail: 'An email address and a password. Nothing else.' },
  {
    step: 'Create your business',
    detail: 'The real onboarding flow sets up your workspace, owner role and default channel.',
  },
  {
    step: 'See only your data',
    detail: 'Every module starts empty and fills with what you and your team add. No samples, no mock records.',
  },
]

/**
 * A guard used by tests and by the page itself: the page must never describe a
 * business that does not exist. This is deliberately strict — any occurrence of
 * a sample-company marker in the rendered copy is a product-direction defect.
 */
export const FABRICATION_MARKERS = ['northstar', 'acme industries', 'sample business', 'demo business']
