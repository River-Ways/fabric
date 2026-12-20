/**
 * The canonical Avenize feature catalogue.
 *
 * One source of truth for what exists, what is coming, and what Avenize intends
 * to expand into after the Ads Gate. Both the public directory
 * (avenize.com/features) and the signed-in directory (/app/features) render
 * from this file, so a capability can never be described differently in two
 * places.
 *
 * Rules this file exists to enforce:
 *  - A feature may only be `available` when it has a real, registered route.
 *  - A feature that is not `available` must never carry a route. "Coming" is
 *    never a link into a live tool.
 *  - No release dates. Status is a product decision recorded here, not page
 *    copy invented at render time.
 *  - Post-Ads entries are direction, not commitments, and are labelled so.
 */

import type { ToolKey } from './useToolAccess'
import type { ModuleKey } from './useModuleAccess'

export type FeatureStatus =
  | 'available'
  | 'in_development'
  | 'planned'
  | 'under_consideration'
  | 'post_ads'

export type FeatureLayer = 'available' | 'coming' | 'ecosystem'

export interface Feature {
  key: string
  name: string
  /** Plain-language description: what it is, in one sentence. */
  summary: string
  /** The problem it solves, for a business owner rather than an engineer. */
  problem: string
  /** What a user can actually accomplish. */
  outcomes: string[]
  related?: string[]
  status: FeatureStatus
  /** App route. Present only when status is `available`. */
  route?: string
  /** Public marketing page, when one exists. */
  publicPath?: string
  toolKey?: ToolKey
  moduleKey?: ModuleKey
  /** Owners and admins only (the destination itself enforces this too). */
  ownerOnly?: boolean
  /** An honest qualifier shown with the entry. */
  note?: string
}

export interface FeatureSection {
  id: string
  layer: FeatureLayer
  title: string
  intro: string
  features: Feature[]
}

export interface CataloguedFeature extends Feature {
  area: string
  layer: FeatureLayer
}

export const FEATURE_STATUS_META: Record<
  FeatureStatus,
  { label: string; description: string }
> = {
  available: {
    label: 'Available',
    description: 'Released. Opening it is subject to your plan and permissions.',
  },
  in_development: {
    label: 'In development',
    description: 'Being built. Not usable yet.',
  },
  planned: {
    label: 'Planned',
    description: 'Accepted into the roadmap. Not scheduled and not usable yet.',
  },
  under_consideration: {
    label: 'Under consideration',
    description: 'Being evaluated. It may change or may not be built.',
  },
  post_ads: {
    label: 'Post-Ads direction',
    description:
      'Part of the wider Avenize ecosystem. Not available, not transactable, and not scheduled before the Ads Gate.',
  },
}

export function layerOf(status: FeatureStatus): FeatureLayer {
  if (status === 'available') return 'available'
  if (status === 'post_ads') return 'ecosystem'
  return 'coming'
}

const SECTIONS: FeatureSection[] = [
  {
    id: 'business_os',
    layer: 'available',
    title: 'Business Operating System',
    intro:
      'The connected core: customers, money, people, work and records in one system instead of separate tools.',
    features: [
      {
        key: 'dashboard',
        name: 'Dashboard',
        summary: 'The screen that answers “what needs me right now?”.',
        problem: 'Important work is scattered across tools, so nothing tells you where to start.',
        outcomes: ['See business state and the next best action', 'Jump straight into the work that needs you'],
        related: ['business-insights', 'tasks'],
        status: 'available',
        route: '/app',
        toolKey: 'dashboard',
      },
      {
        key: 'crm',
        name: 'CRM',
        summary: 'Contacts, leads, deals and follow-ups in one pipeline.',
        problem: 'Customer context is lost between conversations, quotes and delivery.',
        outcomes: ['Track every deal from first contact to close', 'See the customer history behind each opportunity'],
        related: ['quotes', 'performance-intelligence'],
        status: 'available',
        route: '/app/crm',
        publicPath: '/features/crm',
        toolKey: 'crm',
        moduleKey: 'crm',
      },
      {
        key: 'finance',
        name: 'Finance',
        summary: 'Invoices, expenses and the money position of the business.',
        problem: 'Revenue, spending and receivables live in different places, so the real position is unclear.',
        outcomes: ['Raise and track invoices', 'See what has been paid and what is outstanding'],
        related: ['accounting', 'payments', 'reports'],
        status: 'available',
        route: '/app/finance',
        publicPath: '/features/finance',
        toolKey: 'finance',
        moduleKey: 'finance',
      },
      {
        key: 'accounting',
        name: 'Accounting',
        summary: 'Bookkeeping structure behind the numbers: accounts, journals and statements.',
        problem: 'Without a ledger, finance is a list of transactions rather than a set of books.',
        outcomes: ['Keep transactions in a consistent structure', 'Produce statements from the same data'],
        related: ['finance', 'reports'],
        status: 'available',
        route: '/app/accounting',
        publicPath: '/features/accounting',
        toolKey: 'finance',
        moduleKey: 'finance',
      },
      {
        key: 'people',
        name: 'People',
        summary: 'Your team, their roles, profiles and responsibilities.',
        problem: 'When people records are informal, access, accountability and HR work all suffer.',
        outcomes: ['Keep one record per team member', 'Give each person the access their role needs'],
        related: ['approvals', 'projects'],
        status: 'available',
        route: '/app/people',
        publicPath: '/features/people',
        toolKey: 'people',
        moduleKey: 'hr',
      },
      {
        key: 'inventory',
        name: 'Inventory',
        summary: 'Products, stock levels and reorder signals.',
        problem: 'Stock-outs and dead stock are discovered late, after they have cost money.',
        outcomes: ['Know what is in stock', 'Get warned before a product runs out'],
        related: ['procurement', 'finance'],
        status: 'available',
        route: '/app/inventory',
        publicPath: '/features/inventory',
        toolKey: 'inventory',
        moduleKey: 'inventory',
      },
      {
        key: 'tasks',
        name: 'Tasks',
        summary: 'Assigned work with owners and due dates.',
        problem: 'Work agreed in conversation has no owner and quietly disappears.',
        outcomes: ['Assign work to a person', 'Track what is due and what is overdue'],
        related: ['projects', 'approvals'],
        status: 'available',
        route: '/app/tasks',
        publicPath: '/features/tasks',
        toolKey: 'tasks',
        moduleKey: 'tasks',
      },
      {
        key: 'projects',
        name: 'Projects',
        summary: 'Plan and deliver work that takes more than one task.',
        problem: 'Delivery commitments are tracked separately from the people and money that fulfil them.',
        outcomes: ['Group work into a project', 'See progress against the delivery commitment'],
        related: ['tasks', 'people'],
        status: 'available',
        route: '/app/projects',
        publicPath: '/features/projects',
        toolKey: 'projects',
        moduleKey: 'projects',
      },
      {
        key: 'calendar',
        name: 'Calendar',
        summary: 'Schedules, events and deadlines in one view.',
        problem: 'Time commitments are split between personal calendars and business tools.',
        outcomes: ['See the business schedule in one place', 'Keep deadlines next to the work they belong to'],
        related: ['meetings', 'tasks'],
        status: 'available',
        route: '/app/calendar',
        toolKey: 'calendar',
        moduleKey: 'calendar',
      },
      {
        key: 'documents',
        name: 'Documents',
        summary: 'Business files stored against the business, not a personal drive.',
        problem: 'Files live on individual laptops and are lost when someone leaves.',
        outcomes: ['Keep business files in one place', 'Find documents next to the work they relate to'],
        related: ['knowledge'],
        status: 'available',
        route: '/app/documents',
        toolKey: 'knowledge',
        moduleKey: 'knowledge',
      },
      {
        key: 'knowledge',
        name: 'Knowledge',
        summary: 'A shared library of how your business works.',
        problem: 'The same questions are answered repeatedly because nothing is written down.',
        outcomes: ['Write guidance once and reuse it', 'Give new team members a place to start'],
        related: ['documents', 'people'],
        status: 'available',
        route: '/app/knowledge',
        toolKey: 'knowledge',
        moduleKey: 'knowledge',
      },
      {
        key: 'communications',
        name: 'Communications',
        summary: 'Internal team messaging inside the workspace.',
        problem: 'Business conversations move to personal messaging apps and leave no record.',
        outcomes: ['Message the team in one place', 'Keep conversations next to the work'],
        related: ['meetings', 'notifications'],
        status: 'available',
        route: '/app/chat',
        toolKey: 'chat',
        moduleKey: 'chat',
      },
      {
        key: 'campaigns',
        name: 'Campaigns',
        summary: 'Email campaigns with contact lists, sending, opens and clicks.',
        problem: 'Outreach that is not tracked cannot be judged on what it produced.',
        outcomes: ['Send a campaign to a contact list', 'See opens and clicks per campaign'],
        related: ['crm', 'discovery-intelligence'],
        status: 'available',
        route: '/app/campaigns',
        toolKey: 'campaigns',
        moduleKey: 'crm',
      },
      {
        key: 'notifications',
        name: 'Notifications',
        summary: 'Personal alerts for approvals, due work and business events that need you.',
        problem: 'Work that needs a decision is missed when it lives only inside each module.',
        outcomes: ['See what needs you in one list', 'Mark alerts as read'],
        related: ['tasks', 'approvals'],
        status: 'available',
        route: '/app/notifications',
      },
      {
        key: 'meetings',
        name: 'Meetings',
        summary: 'Schedule meetings and keep the outcome with the record.',
        problem: 'Decisions made in meetings are not connected to the work that follows.',
        outcomes: ['Schedule and join a meeting', 'Capture the outcome so it can be acted on'],
        related: ['tasks', 'documents'],
        status: 'available',
        route: '/app/meetings',
        toolKey: 'meetings',
      },
      {
        key: 'approvals',
        name: 'Approvals',
        summary: 'Requests that need a manager or owner to sign off.',
        problem: 'Spending and changes are approved informally, with no audit trail.',
        outcomes: ['Route a request to the right approver', 'Keep a record of who approved what'],
        related: ['people', 'finance'],
        status: 'available',
        route: '/app/approvals',
        toolKey: 'approvals',
        moduleKey: 'approvals',
      },
      {
        key: 'quotes',
        name: 'Quotes',
        summary: 'Price proposals sent to prospective customers.',
        problem: 'Quotes are rebuilt in documents and disconnected from the deal they belong to.',
        outcomes: ['Create a quote from a customer record', 'Track whether it was sent, accepted or lost'],
        related: ['crm', 'orders'],
        status: 'available',
        route: '/app/quotes',
        toolKey: 'crm',
        moduleKey: 'crm',
      },
      {
        key: 'orders',
        name: 'Orders',
        summary: 'Committed demand moving through fulfilment to completion.',
        problem: 'An accepted quote still needs a tracked order before delivery and payment can follow.',
        outcomes: ['Track an order through fulfilment', 'See committed revenue that has not completed'],
        related: ['quotes', 'payments', 'projects'],
        status: 'available',
        route: '/app/orders',
        toolKey: 'crm',
        moduleKey: 'crm',
      },
      {
        key: 'payments',
        name: 'Payments',
        summary: 'Record money received and money owed.',
        problem: 'Payments are reconciled by hand, so receivables drift from reality.',
        outcomes: ['Record a payment against an invoice', 'See the outstanding balance'],
        related: ['finance', 'accounting'],
        status: 'available',
        route: '/app/payments',
        toolKey: 'finance',
        moduleKey: 'finance',
      },
      {
        key: 'procurement',
        name: 'Procurement',
        summary: 'Purchase requests, supplier quotes and purchase orders.',
        problem: 'Buying happens over email, so prices and approvals cannot be compared.',
        outcomes: ['Request and compare supplier quotes', 'Turn an approved request into a purchase order'],
        related: ['inventory', 'approvals'],
        status: 'available',
        route: '/app/procurement',
        toolKey: 'inventory',
        moduleKey: 'procurement',
      },
      {
        key: 'legal',
        name: 'Legal',
        summary: 'Contracts, obligations and the dates that matter.',
        problem: 'Contract renewals and obligations are missed because nothing tracks them.',
        outcomes: ['Keep contracts in one register', 'See obligations and expiry dates'],
        related: ['documents', 'risks'],
        status: 'available',
        route: '/app/legal',
        moduleKey: 'legal',
      },
      {
        key: 'risks',
        name: 'Risk register',
        summary: 'Business risks scored by likelihood and impact, with owners and mitigations.',
        problem: 'Risks that are not written down are discovered only when they happen.',
        outcomes: ['Record a risk with a score', 'Assign an owner and a mitigation plan'],
        related: ['legal', 'business-health'],
        status: 'available',
        route: '/app/risks',
        moduleKey: 'self_audit',
      },
    ],
  },
  {
    id: 'intelligence',
    layer: 'available',
    title: 'Sarah and Business Intelligence',
    intro:
      'The reasoning layer. It reads the data the business already records and explains what is happening, why, and what to do next.',
    features: [
      {
        key: 'sarah-ai',
        name: 'Sarah AI',
        summary: 'Ask questions about your business and get answers from your own data.',
        problem: 'Getting an answer means opening several tools and joining the numbers yourself.',
        outcomes: ['Ask a plain-language question', 'Get an answer that cites the data it used'],
        related: ['business-insights', 'business-health'],
        status: 'available',
        route: '/app/ask',
        toolKey: 'dashboard',
      },
      {
        key: 'business-insights',
        name: 'Business insights',
        summary: 'Cross-module intelligence: bottlenecks, risks, cash forecasts and recommendations.',
        problem: 'Each module shows its own numbers, so problems that span modules stay invisible.',
        outcomes: ['See recommendations with their evidence', 'Track whether an action improved the outcome'],
        related: ['business-health', 'reports'],
        status: 'available',
        route: '/app/intelligence',
        toolKey: 'dashboard',
        moduleKey: 'intelligence',
      },
      {
        key: 'business-health',
        name: 'Business health',
        summary: 'One explainable score, broken down by dimension.',
        problem: 'A single headline number is useless unless you can see what produced it.',
        outcomes: ['See the dimensions behind the score', 'See which dimensions lack enough data'],
        related: ['business-insights', 'performance-intelligence'],
        status: 'available',
        route: '/app/cockpit',
        toolKey: 'dashboard',
        moduleKey: 'cockpit',
      },
      {
        key: 'performance-intelligence',
        name: 'Performance intelligence',
        summary: 'Sales targets, attainment and commission context.',
        problem: 'Performance is reviewed after the quarter, when it is too late to change it.',
        outcomes: ['Compare attainment with target', 'See where performance is drifting'],
        related: ['crm', 'business-health'],
        status: 'available',
        route: '/app/sales-performance',
        toolKey: 'crm',
        moduleKey: 'crm',
      },
      {
        key: 'industry-intelligence',
        name: 'Industry intelligence',
        summary: 'Market context and benchmarks for the sector you operate in.',
        problem: 'A business cannot tell whether its numbers are good or merely normal for its market.',
        outcomes: ['Compare against available market context', 'See the source and limits of each benchmark'],
        related: ['business-insights'],
        status: 'available',
        route: '/app/market',
        toolKey: 'dashboard',
        moduleKey: 'market',
        note: 'Benchmarks are only shown when real data is available. Avenize does not invent market figures.',
      },
      {
        key: 'discovery-intelligence',
        name: 'Discovery intelligence',
        summary: 'How your business is found: search, AI answers and content opportunities.',
        problem: 'Being invisible in search and AI answers is hard to see and harder to fix.',
        outcomes: ['See where you appear and where competitors do', 'Turn gaps into reviewed content opportunities'],
        related: ['industry-intelligence', 'campaigns'],
        status: 'available',
        route: '/app/discovery',
        toolKey: 'social',
        moduleKey: 'discovery',
      },
      {
        key: 'owner-intelligence',
        name: 'Owner intelligence',
        summary: 'Private adoption, workflow and automation health for owners and admins.',
        problem: 'Owners cannot see which parts of the business system are actually being used.',
        outcomes: ['See feature adoption and abandoned workflows', 'See automation health without reading logs'],
        related: ['business-health'],
        status: 'available',
        route: '/app/owner-intelligence',
        toolKey: 'dashboard',
        moduleKey: 'self_audit',
        ownerOnly: true,
        note: 'Operational and usage data only. Payroll, legal and disciplinary content is excluded by construction.',
      },
    ],
  },
  {
    id: 'coming',
    layer: 'coming',
    title: 'Coming to Avenize',
    intro:
      'Capabilities that are being built or considered. These are visible after sign-in so the roadmap is honest rather than promotional. None of them are usable yet.',
    features: [
      {
        key: 'business-graph',
        name: 'Business Graph',
        summary: 'A traversable map of how customers, deals, invoices, projects and people connect.',
        problem: 'Impact is hard to judge: “if this customer leaves, what else changes?”',
        outcomes: ['Explore relationships between business entities', 'See downstream impact before making a change'],
        related: ['business-insights', 'need-engine'],
        status: 'planned',
        note: 'The relationship model already underpins the intelligence layer. A customer-facing explorer is not built.',
      },
      {
        key: 'need-engine',
        name: 'Need Engine',
        summary: 'Matches a genuine business need to relevant providers, products and services.',
        problem: 'Buying decisions start from vendor marketing rather than from the need the business actually has.',
        outcomes: ['Describe a need and see relevant matches', 'Control what is shared and with whom'],
        related: ['business-graph', 'sponsored-demand'],
        status: 'planned',
        note: 'Foundation for Sponsored Demand. Matching will require consent, permissions and auditability.',
      },
      {
        key: 'advanced-insights',
        name: 'Advanced business insights',
        summary: 'Deeper trend detection, forecasting and anomaly explanations across the business.',
        problem: 'Current insights explain what changed, but not always what is likely next.',
        outcomes: ['See earlier warning of emerging trends', 'Understand anomalies with their evidence'],
        related: ['business-insights', 'business-health'],
        status: 'planned',
      },
      {
        key: 'unified-inbox',
        name: 'Unified business inbox',
        summary: 'One place for customer conversations across the channels a business uses.',
        problem: 'Customer messages are spread across email, chat and social, so replies are missed.',
        outcomes: ['See customer conversations in one queue', 'Reply without switching tools'],
        related: ['communications', 'crm'],
        status: 'in_development',
      },
      {
        key: 'advanced-automation',
        name: 'Advanced workflow automation',
        summary: 'Multi-step workflows with conditions, approvals and recovery.',
        problem: 'Simple rules handle single steps, but real processes span several people and checks.',
        outcomes: ['Model a multi-step process', 'Recover safely when a step fails'],
        related: ['automations', 'approvals'],
        status: 'under_consideration',
      },
      {
        key: 'reports',
        name: 'Reports',
        summary: 'Structured reporting across the business.',
        problem: 'Reporting means exporting data and rebuilding the same spreadsheet each month.',
        outcomes: ['Run reports over live business data', 'Share a consistent view with the team'],
        related: ['finance', 'business-insights'],
        // module_status.ready = false: the page still reads mock aggregates, so
        // the module gate blocks it. Claiming "available" would be false.
        status: 'in_development',
        toolKey: 'reports',
        moduleKey: 'reports',
        note: 'Being rebuilt on live business data. The module is switched off until that lands.',
      },
      {
        key: 'automations',
        name: 'Automations',
        summary: 'Rules that run an action when something happens.',
        problem: 'Repetitive follow-up work depends on someone remembering to do it.',
        outcomes: ['Trigger an action from a business event', 'Remove repeat manual steps'],
        related: ['tasks', 'communications'],
        // module_status.ready = false: the gate blocks /app/automations for
        // every customer, so it cannot be described as available.
        status: 'in_development',
        toolKey: 'automations',
        moduleKey: 'automations',
        note: 'The execution engine is being completed before the module is switched on.',
      },
    ],
  },
  {
    id: 'marketplace',
    layer: 'ecosystem',
    title: 'Avenize Marketplace',
    intro:
      'A business-to-business marketplace where demand and supply meet inside the same system that runs the business. Post-Ads direction.',
    features: [
      {
        key: 'marketplace-products',
        name: 'Products',
        summary: 'Discover and purchase business products from verified sellers.',
        problem: 'Sourcing business products means juggling marketplaces that know nothing about your operations.',
        outcomes: ['Discover products by business need', 'Buy with the purchase recorded against the business'],
        status: 'post_ads',
      },
      {
        key: 'marketplace-services',
        name: 'Services',
        summary: 'Find professionals and service providers for specific business work.',
        problem: 'Finding a reliable provider is word of mouth, with little evidence of fit.',
        outcomes: ['Discover providers by service and location', 'Compare before engaging'],
        status: 'post_ads',
      },
      {
        key: 'marketplace-suppliers',
        name: 'Suppliers',
        summary: 'Find and evaluate suppliers for ongoing business needs.',
        problem: 'Supplier discovery and evaluation is manual and rarely documented.',
        outcomes: ['Build a shortlist of suppliers', 'Keep evaluation evidence with the supplier record'],
        status: 'post_ads',
      },
      {
        key: 'marketplace-partners',
        name: 'Partners',
        summary: 'Find distribution, delivery and joint-venture partners.',
        problem: 'Partnership opportunities depend on networks a small business does not have.',
        outcomes: ['Discover potential partners', 'Start a conversation with context'],
        status: 'post_ads',
      },
      {
        key: 'marketplace-software',
        name: 'Software and integrations',
        summary: 'Discover and install business software that connects to Avenize.',
        problem: 'Integrations are chosen before anyone knows whether they fit the business system.',
        outcomes: ['Find integrations by the job they do', 'Connect only what the business has authorised'],
        status: 'post_ads',
      },
      {
        key: 'marketplace-training',
        name: 'Training',
        summary: 'Find courses and professional development for the team.',
        problem: 'Team development is ad hoc and disconnected from the work the business needs done.',
        outcomes: ['Discover relevant training', 'Assign development to a team member'],
        status: 'post_ads',
      },
      {
        key: 'marketplace-resources',
        name: 'Business resources',
        summary: 'Templates, guides and operational resources from vetted providers.',
        problem: 'Businesses rebuild the same documents instead of starting from a sound template.',
        outcomes: ['Find a resource for a specific task', 'Adopt it inside the workspace'],
        status: 'post_ads',
      },
      {
        key: 'marketplace-opportunities',
        name: 'Opportunities',
        summary: 'Contracts, tenders and partnership opportunities that match the business.',
        problem: 'Relevant opportunities are missed because discovery is fragmented.',
        outcomes: ['See opportunities that match your capabilities', 'Respond with your business profile'],
        status: 'post_ads',
      },
      {
        key: 'marketplace-bookings',
        name: 'Bookings',
        summary: 'Book business services and provider appointments.',
        problem: 'Booking a business service happens outside the system that tracks the work.',
        outcomes: ['Book a provider', 'Keep the booking with the related work'],
        status: 'post_ads',
      },
      {
        key: 'marketplace-procurement',
        name: 'Marketplace procurement',
        summary: 'Request quotations, compare offers and purchase from marketplace suppliers.',
        problem: 'Comparing supplier offers is manual, and the comparison is rarely recorded.',
        outcomes: ['Request quotes from several suppliers', 'Compare and purchase with an audit trail'],
        status: 'post_ads',
        note: 'Procurement already exists inside the workspace. Marketplace sourcing is the post-Ads expansion.',
      },
      {
        key: 'marketplace-orders',
        name: 'Marketplace orders',
        summary: 'Track marketplace purchases from order to delivery.',
        problem: 'Purchases made on marketplaces disappear from the business record.',
        outcomes: ['Track a marketplace order', 'Reconcile it with inventory and finance'],
        status: 'post_ads',
      },
      {
        key: 'marketplace-reviews',
        name: 'Reviews',
        summary: 'Verified reviews from businesses that actually transacted.',
        problem: 'Marketplace reviews are easy to game and hard to trust.',
        outcomes: ['Read reviews tied to real transactions', 'Leave a review after delivery'],
        status: 'post_ads',
      },
    ],
  },
  {
    id: 'commerce',
    layer: 'ecosystem',
    title: 'Websites and Commerce',
    intro:
      'Avenize-managed storefronts and customer portals that share the same catalogue, payments and orders as the operating system. Post-Ads direction.',
    features: [
      {
        key: 'website-builder',
        name: 'Website builder',
        summary: 'Publish a business website from the same records you already maintain.',
        problem: 'A separate website means duplicating products, services and contact details.',
        outcomes: ['Publish pages from business records', 'Keep content consistent with the workspace'],
        status: 'post_ads',
      },
      {
        key: 'storefronts',
        name: 'Online storefronts',
        summary: 'Sell products online with stock and orders connected to inventory.',
        problem: 'Storefront stock and workspace stock disagree, so orders oversell.',
        outcomes: ['Sell from live stock', 'Receive orders directly into operations'],
        status: 'post_ads',
      },
      {
        key: 'ecommerce',
        name: 'Ecommerce',
        summary: 'Full online selling: catalogue, checkout, fulfilment and returns.',
        problem: 'Ecommerce is usually a second business system that has to be reconciled.',
        outcomes: ['Run checkout and fulfilment in one place', 'Reconcile revenue without exports'],
        status: 'post_ads',
      },
      {
        key: 'catalogues',
        name: 'Catalogues',
        summary: 'Shareable product and service catalogues with current pricing.',
        problem: 'Catalogues are sent as stale PDFs with prices that no longer apply.',
        outcomes: ['Share a live catalogue', 'Control who can see which prices'],
        status: 'post_ads',
      },
      {
        key: 'commerce-payments',
        name: 'Commerce payments',
        summary: 'Accept online payments from storefronts and customer portals.',
        problem: 'Online payments arrive in a separate provider account and need manual matching.',
        outcomes: ['Accept payment at checkout', 'Match it to the order and the ledger'],
        status: 'post_ads',
        note: 'Subscription and invoice payments already exist. Storefront checkout is the expansion.',
      },
      {
        key: 'commerce-orders',
        name: 'Commerce orders',
        summary: 'Online orders flowing into the same order record as other sales.',
        problem: 'Online orders and direct sales are tracked separately.',
        outcomes: ['See every order in one place', 'Fulfil from one queue'],
        status: 'post_ads',
      },
      {
        key: 'customer-portals',
        name: 'Customer portals',
        summary: 'A signed-in space where customers see quotes, orders and documents.',
        problem: 'Customers ask for status updates because they cannot see progress themselves.',
        outcomes: ['Give customers a scoped view', 'Reduce status-chasing'],
        status: 'post_ads',
      },
    ],
  },
  {
    id: 'growth',
    layer: 'ecosystem',
    title: 'Growth and Advertising',
    intro:
      'Avenize-native growth tools, built on consented business needs rather than a generic advertising feed. Post-Ads direction.',
    features: [
      {
        key: 'ads-studio',
        name: 'Ads Studio',
        summary: 'Create and manage campaigns from inside the business system.',
        problem: 'Advertising lives in separate platforms that cannot see business outcomes.',
        outcomes: ['Create a campaign with a clear objective', 'Connect spend to business results'],
        status: 'post_ads',
      },
      {
        key: 'audience-intelligence',
        name: 'Audience Intelligence',
        summary: 'Understand which audiences a business can responsibly reach.',
        problem: 'Audience targeting usually depends on data the business does not own or control.',
        outcomes: ['See consented audience insight', 'Target without exposing private business data'],
        status: 'post_ads',
      },
      {
        key: 'ads-network',
        name: 'Avenize Ads Network',
        summary: 'A network where relevant businesses can reach each other.',
        problem: 'B2B advertising is dominated by networks that do not understand small-business context.',
        outcomes: ['Reach businesses with a genuine fit', 'Keep placement quality measurable'],
        status: 'post_ads',
      },
      {
        key: 'sponsored-demand',
        name: 'Sponsored Demand',
        summary: 'Providers pay to appear when their offer matches a real business need.',
        problem: 'Generic ads interrupt; they do not answer the need the business actually has.',
        outcomes: ['Surface relevant providers at the moment of need', 'Keep matching consented and auditable'],
        status: 'post_ads',
        note: 'Business data is never sold to advertisers. Matching requires consent, permissions and auditability.',
      },
      {
        key: 'ad-campaign-management',
        name: 'Campaign management',
        summary: 'Plan, run and measure advertising campaigns alongside other demand work.',
        problem: 'Campaigns are managed in isolation from the leads and revenue they produce.',
        outcomes: ['Manage campaigns in one place', 'See which campaign produced which revenue'],
        status: 'post_ads',
        note: 'Email campaigns are available today. Paid advertising management is the expansion.',
      },
      {
        key: 'ad-performance-analytics',
        name: 'Advertising performance analytics',
        summary: 'Measure advertising against real business outcomes, not just clicks.',
        problem: 'Click metrics do not tell a business whether advertising made money.',
        outcomes: ['Attribute revenue to campaigns', 'See cost against contribution'],
        status: 'post_ads',
      },
    ],
  },
  {
    id: 'learning',
    layer: 'ecosystem',
    title: 'Learning and Community',
    intro:
      'Business education and a community of operators, connected to the work rather than separate from it. Post-Ads direction.',
    features: [
      {
        key: 'business-education',
        name: 'Business education',
        summary: 'Practical education for running a business, not generic course content.',
        problem: 'Business owners learn by trial and error because guidance is generic.',
        outcomes: ['Learn a capability when it is needed', 'Apply it to your own business'],
        status: 'post_ads',
      },
      {
        key: 'courses',
        name: 'Courses',
        summary: 'Structured courses with progress and completion.',
        problem: 'Training is informal, so nobody knows who has actually learned what.',
        outcomes: ['Assign a course to a team member', 'Track completion'],
        status: 'post_ads',
      },
      {
        key: 'learning-paths',
        name: 'Learning paths',
        summary: 'Sequenced development from first principles to advanced practice.',
        problem: 'Development is a list of unrelated courses with no progression.',
        outcomes: ['Follow a path for a role', 'Build capability over time'],
        status: 'post_ads',
      },
      {
        key: 'business-community',
        name: 'Business community',
        summary: 'A community of operators sharing what actually works.',
        problem: 'Business owners are isolated, and advice is often unverified.',
        outcomes: ['Learn from comparable businesses', 'Share experience with context'],
        status: 'post_ads',
      },
      {
        key: 'expert-guidance',
        name: 'Expert guidance',
        summary: 'Access to vetted specialists for specific business problems.',
        problem: 'Finding trustworthy specialist advice is slow and unverifiable.',
        outcomes: ['Find a specialist for a defined problem', 'Keep the engagement documented'],
        status: 'post_ads',
      },
      {
        key: 'professional-development',
        name: 'Professional development',
        summary: 'Development plans tied to the work the business needs done.',
        problem: 'Development is disconnected from business capability gaps.',
        outcomes: ['Plan development against a capability gap', 'Track progress with the team'],
        status: 'post_ads',
      },
    ],
  },
  {
    id: 'global',
    layer: 'ecosystem',
    title: 'Global Business Opportunities',
    intro:
      'Country-to-country market intelligence and cross-border discovery. Post-Ads direction.',
    features: [
      {
        key: 'country-market-intelligence',
        name: 'Country-to-country market intelligence',
        summary: 'Compare markets across countries using sourced data.',
        problem: 'International expansion decisions are made on anecdote.',
        outcomes: ['Compare market conditions', 'See the source behind each figure'],
        status: 'post_ads',
      },
      {
        key: 'market-gaps',
        name: 'Market gaps',
        summary: 'Identify demand that is not adequately served in a market.',
        problem: 'Gaps are noticed by luck rather than by analysis.',
        outcomes: ['See undersupplied categories', 'Judge whether the gap fits your capability'],
        status: 'post_ads',
      },
      {
        key: 'currency-market-intelligence',
        name: 'Currency and market intelligence',
        summary: 'Currency exposure and pricing context for cross-border trade.',
        problem: 'Currency movement quietly changes margin on international work.',
        outcomes: ['See exposure by currency', 'Price with current context'],
        status: 'post_ads',
      },
      {
        key: 'b2b-discovery',
        name: 'B2B discovery',
        summary: 'Find businesses to buy from, sell to or partner with across borders.',
        problem: 'Cross-border business discovery depends on intermediaries.',
        outcomes: ['Discover businesses by capability and market', 'Start with verified context'],
        status: 'post_ads',
      },
      {
        key: 'international-expansion',
        name: 'International expansion',
        summary: 'Plan entry into a new market with the operational implications visible.',
        problem: 'Expansion plans ignore operational, tax and staffing consequences.',
        outcomes: ['Model an expansion', 'See the operational dependencies'],
        status: 'post_ads',
      },
    ],
  },
  {
    id: 'infrastructure',
    layer: 'ecosystem',
    title: 'Advanced Business Infrastructure',
    intro:
      'The platform layer for businesses and partners who build on Avenize. Post-Ads direction.',
    features: [
      {
        key: 'ai-agents',
        name: 'AI agents',
        summary: 'Bounded agents that carry out defined business work with oversight.',
        problem: 'Automation handles rules, but not work that needs judgement across several steps.',
        outcomes: ['Delegate a defined task to an agent', 'Review what it did and why'],
        status: 'post_ads',
      },
      {
        key: 'industry-automation',
        name: 'Advanced industry automation',
        summary: 'Industry-specific automation for sectors with specialised processes.',
        problem: 'Generic automation cannot express industry-specific compliance and process rules.',
        outcomes: ['Adopt sector-specific workflows', 'Keep the compliance trail'],
        status: 'post_ads',
      },
      {
        key: 'developer-platform',
        name: 'Developer platform',
        summary: 'A supported platform for building on Avenize.',
        problem: 'Building on the product today means working against an internal contract.',
        outcomes: ['Build against a supported contract', 'Ship with versioning and deprecation policy'],
        status: 'post_ads',
        note: 'API keys and webhooks are available today. A supported developer platform is the expansion.',
      },
      {
        key: 'apis-sdks',
        name: 'APIs and SDKs',
        summary: 'Documented APIs and SDKs for common languages.',
        problem: 'Integrations are rebuilt per customer because there is no shared toolkit.',
        outcomes: ['Integrate with a documented API', 'Use an SDK instead of raw requests'],
        status: 'post_ads',
      },
      {
        key: 'external-integrations',
        name: 'External integrations',
        summary: 'Certified connections to the systems businesses already run.',
        problem: 'Uncertified integrations break silently and are hard to support.',
        outcomes: ['Connect a certified integration', 'See its health and failures'],
        status: 'post_ads',
      },
      {
        key: 'partner-ecosystem',
        name: 'Partner ecosystem',
        summary: 'A partner programme for implementers, resellers and specialists.',
        problem: 'Businesses cannot find trusted help to implement and extend the system.',
        outcomes: ['Find a vetted partner', 'Keep delivery accountable'],
        status: 'post_ads',
      },
    ],
  },
]

export const FEATURE_SECTIONS: FeatureSection[] = SECTIONS

export const FEATURES: CataloguedFeature[] = SECTIONS.flatMap((section) =>
  section.features.map((feature) => ({
    ...feature,
    area: section.title,
    layer: section.layer,
  })),
)

export const FEATURE_BY_KEY: ReadonlyMap<string, CataloguedFeature> = new Map(
  FEATURES.map((feature) => [feature.key, feature]),
)

export const LAYERS: { id: FeatureLayer; label: string; description: string }[] = [
  {
    id: 'available',
    label: 'Available',
    description: 'What you can use today, subject to your plan and permissions.',
  },
  {
    id: 'coming',
    label: 'Coming',
    description: 'What is being built or considered. Visible after sign-in. Not usable yet.',
  },
  {
    id: 'ecosystem',
    label: 'Ecosystem',
    description: 'The wider marketplace, commerce, growth, learning and global direction. Post-Ads.',
  },
]

export const ECOSYSTEM_GUARDRAILS = [
  'Post-Ads capabilities are direction, not commitments. They are not available, not transactable, and carry no release date.',
  'Sponsored Demand matches providers to a genuine business need. Business data is never sold to advertisers.',
  'Matching requires consent, permissions and auditability. Sensitive business information is excluded by construction.',
  'Nothing here changes your current access. Opening a feature is always decided by your plan, your role and the module gate.',
]

export function sectionsForLayer(layer: FeatureLayer): FeatureSection[] {
  return FEATURE_SECTIONS.filter((section) => section.layer === layer)
}

export function featuresForLayer(layer: FeatureLayer): CataloguedFeature[] {
  return FEATURES.filter((feature) => feature.layer === layer)
}

/** Public marketing pages that must exist for the catalogue to be truthful. */
export function publicFeatures(): CataloguedFeature[] {
  return FEATURES.filter((feature) => Boolean(feature.publicPath))
}

export interface FeatureMatch {
  feature: CataloguedFeature
  section: FeatureSection
}

/**
 * Case-insensitive search over name, summary, problem, outcomes, area and key.
 * An empty query returns everything so the directory never renders blank.
 */
export function searchFeatures(query: string, layer?: FeatureLayer): FeatureMatch[] {
  const needle = query.trim().toLowerCase()
  const sections = layer ? sectionsForLayer(layer) : FEATURE_SECTIONS
  const matches: FeatureMatch[] = []
  for (const section of sections) {
    for (const feature of section.features) {
      if (!needle) {
        matches.push({ feature: { ...feature, area: section.title, layer: section.layer }, section })
        continue
      }
      const haystack = [
        feature.name,
        feature.summary,
        feature.problem,
        section.title,
        feature.key,
        ...feature.outcomes,
        ...(feature.related ?? []),
      ]
        .join(' ')
        .toLowerCase()
      if (haystack.includes(needle)) {
        matches.push({ feature: { ...feature, area: section.title, layer: section.layer }, section })
      }
    }
  }
  return matches
}

/**
 * Interest is a request for a near-term capability. Post-Ads direction is not
 * something a person can meaningfully register for yet, so it is excluded.
 */
export function canRegisterInterest(feature: Pick<Feature, 'status'>): boolean {
  return layerOf(feature.status) === 'coming'
}

export type FeatureAccessState = 'open' | 'requires_access' | 'not_enabled' | 'coming'

export interface FeatureAccessContext {
  /** True when the tool is both entitled and permitted for this person. */
  isToolAuthorized: (toolKey: string) => boolean
  /** True when the module gate reports entitled AND ready. */
  isModuleAccessible: (moduleKey: string) => boolean
  /**
   * False when the module list could not be read. In that case the module
   * check is skipped: the route gate remains the authority, and the directory
   * must not invent a restriction.
   */
  moduleStateKnown: boolean
  isPrivileged: boolean
}

/**
 * Resolve what the directory may offer for a feature.
 *
 * Order matters: an unreleased feature can never be opened even if its tool is
 * authorised, and a role restriction is reported before a plan restriction so
 * a staff member is not told to upgrade for something an owner must grant.
 */
export function resolveFeatureAccess(
  feature: Pick<Feature, 'status' | 'toolKey' | 'moduleKey' | 'ownerOnly'>,
  context: FeatureAccessContext,
): FeatureAccessState {
  if (feature.status !== 'available') return 'coming'
  if (feature.ownerOnly && !context.isPrivileged) return 'requires_access'
  if (feature.toolKey && !context.isToolAuthorized(feature.toolKey)) return 'requires_access'
  if (
    feature.moduleKey &&
    context.moduleStateKnown &&
    !context.isModuleAccessible(feature.moduleKey)
  ) {
    return 'not_enabled'
  }
  return 'open'
}

export const ACCESS_COPY: Record<
  FeatureAccessState,
  { label: string; hint: string }
> = {
  open: { label: 'Open', hint: 'Opens inside your workspace.' },
  requires_access: {
    label: 'Not available to you',
    hint: 'Your plan or role does not include this. An owner or admin can change it.',
  },
  not_enabled: {
    label: 'Not enabled yet',
    hint: 'This module is not switched on for your workspace yet.',
  },
  coming: {
    label: 'Not available yet',
    hint: 'This is not released. Registering interest records your request; it does not commit a release date.',
  },
}
