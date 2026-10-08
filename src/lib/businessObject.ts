/**
 * Business-object primitive — one shape for "a record a user can act on".
 *
 * Sarah's answers, global search results, activity entries and relationship
 * links all resolve to real Avenize records. They must agree on three things
 * or the product feels like separate tools stitched together:
 *
 *   1. what kind of object it is        -> BusinessObjectType
 *   2. how the user opens it            -> businessObjectRoute()
 *   3. what it is called, and its noun  -> labels + businessObjectNoun()
 *
 * Deliberately deterministic and dependency-free. No React, no Supabase, no
 * business data: the server decides facts, this module decides vocabulary.
 */

export const BUSINESS_OBJECT_TYPES = [
  'person',
  'company',
  'contact',
  'deal',
  'project',
  'task',
  'invoice',
  'expense',
  'meeting',
  'document',
  'product',
  'employee',
  'payment',
] as const

export type BusinessObjectType = (typeof BUSINESS_OBJECT_TYPES)[number]

/** Whole-record route for a type — the fallback when no specific id is known. */
const TYPE_ROUTES: Record<BusinessObjectType, string> = {
  person: '/app/people',
  company: '/app/crm',
  contact: '/app/crm',
  deal: '/app/crm',
  project: '/app/projects',
  task: '/app/tasks',
  invoice: '/app/invoices',
  expense: '/app/expenses',
  meeting: '/app/meetings',
  document: '/app/documents',
  product: '/app/inventory',
  employee: '/app/people',
  payment: '/app/payments',
}

const TYPE_LABELS: Record<BusinessObjectType, string> = {
  person: 'Person',
  company: 'Company',
  contact: 'Contact',
  deal: 'Deal',
  project: 'Project',
  task: 'Task',
  invoice: 'Invoice',
  expense: 'Expense',
  meeting: 'Meeting',
  document: 'Document',
  product: 'Product',
  employee: 'Employee',
  payment: 'Payment',
}

/** Type nouns used in sentences, so copy reads "3 invoices" not "3 invoice". */
const TYPE_NOUNS: Record<BusinessObjectType, [string, string]> = {
  person: ['person', 'people'],
  company: ['company', 'companies'],
  contact: ['contact', 'contacts'],
  deal: ['deal', 'deals'],
  project: ['project', 'projects'],
  task: ['task', 'tasks'],
  invoice: ['invoice', 'invoices'],
  expense: ['expense', 'expenses'],
  meeting: ['meeting', 'meetings'],
  document: ['document', 'documents'],
  product: ['product', 'products'],
  employee: ['employee', 'employees'],
  payment: ['payment', 'payments'],
}

/**
 * Server search types (business_search p_types) mapped onto business-object
 * types. Kept explicit so a new server type never silently renders as an
 * unlabelled row.
 */
const SEARCH_TYPE_MAP: Record<string, BusinessObjectType> = {
  staff: 'person',
  contact: 'contact',
  lead: 'contact',
  deal: 'deal',
  meeting: 'meeting',
  objective: 'project',
  quote: 'invoice',
  order: 'invoice',
  task: 'task',
  activity: 'document',
}

export function isBusinessObjectType(value: unknown): value is BusinessObjectType {
  return typeof value === 'string' && (BUSINESS_OBJECT_TYPES as readonly string[]).includes(value)
}

export function businessObjectLabel(type: BusinessObjectType): string {
  return TYPE_LABELS[type]
}

/** Noun for a type, already pluralised when count !== 1. */
export function businessObjectNoun(type: BusinessObjectType, count = 1): string {
  const [singular, plural] = TYPE_NOUNS[type]
  return count === 1 ? singular : plural
}

/** Map a server search type to a business-object type, or null when unknown. */
export function businessObjectTypeFromSearchType(type: string): BusinessObjectType | null {
  return SEARCH_TYPE_MAP[type] ?? null
}

/**
 * Canonical route for opening an object. A specific record id is used when the
 * destination module supports deep-linking to it; otherwise the whole-record
 * route is returned so the action always lands somewhere real.
 *
 * `route` on a resolved object (server-supplied) always wins — this is only the
 * fallback used when constructing an object locally.
 */
export function businessObjectRoute(type: BusinessObjectType, id?: string | null): string {
  const base = TYPE_ROUTES[type]
  return id ? `${base}?record=${encodeURIComponent(id)}` : base
}

/** A source is where an answer came from, in user language — never table names. */
export type BusinessObjectSource = {
  label: string
  type?: BusinessObjectType
  route?: string
}

export type BusinessObjectAction = {
  label: string
  route?: string
  /** True when the action changes data rather than navigating to it. */
  consequential?: boolean
}

export type BusinessObject = {
  type: BusinessObjectType
  title: string
  subtitle?: string
  /** Small labelled facts, e.g. "Pipeline value" -> "₦12.4M". */
  fields?: Array<{ label: string; value: string }>
  route: string
  owner?: { name: string; route?: string }
  actions?: BusinessObjectAction[]
  source?: BusinessObjectSource
}

/**
 * Turn raw source strings into user-facing provenance. Sources arrive as
 * machine keys ("metric:revenue", "invoices", "decision engine"); users must
 * see "Revenue", "Invoices", "Decision engine".
 */
export function humanizeSource(raw: string): string {
  const value = (raw ?? '').trim()
  if (!value) return ''
  const afterPrefix = value.includes(':') ? value.slice(value.indexOf(':') + 1) : value
  return afterPrefix
    .replace(/[_-]+/g, ' ')
    .replace(/\s+/g, ' ')
    .trim()
    .replace(/^./, (c) => c.toUpperCase())
}

export function humanizeSources(raw: Array<string | null | undefined> | null | undefined): string[] {
  if (!Array.isArray(raw)) return []
  const seen = new Set<string>()
  const out: string[] = []
  for (const item of raw) {
    const label = humanizeSource(String(item ?? ''))
    if (!label || seen.has(label)) continue
    seen.add(label)
    out.push(label)
  }
  return out
}
