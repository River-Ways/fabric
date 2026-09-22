/**
 * Command-centre state model.
 *
 * The dashboard previously collapsed every unknown into the string
 * "building the picture" and then offered the function's generic CTA
 * ("Open CRM") as the next move. That reads as advice but is not: it is the
 * same sentence and the same link for a brand-new business and for one whose
 * intelligence pipeline merely failed to load.
 *
 * This module derives explicit states from observable evidence, and — when
 * evidence is missing — names the specific missing record and the action that
 * creates it, so the next move corresponds to the gap rather than to the
 * presence of a module.
 *
 * Pure functions only: the component renders what this returns.
 */

export type CommandCenterStatus =
  | 'loading'
  | 'error'
  | 'insufficient_evidence'
  | 'building_picture'
  | 'attention_required'
  | 'action_available'
  | 'ready'

/** A business record whose presence makes downstream intelligence possible. */
export interface EvidenceSignal {
  key: string
  /** Singular noun for this record, e.g. "customer". */
  singular: string
  /** Plural noun, e.g. "customers". */
  plural: string
  /** Why its absence suppresses downstream intelligence. */
  why: string
  /** Where the user creates the first one. */
  route: string
  /** Exactly what clicking the action does. */
  createLabel: string
}

/**
 * The evidence chain. Ordered by how much downstream intelligence each record
 * unlocks: a customer makes a deal possible, a deal makes an invoice possible,
 * an invoice makes revenue reporting possible. Execution evidence comes last
 * because it explains delivery rather than creating demand.
 */
export const EVIDENCE_CHAIN: readonly EvidenceSignal[] = [
  {
    key: 'contacts',
    singular: 'customer',
    plural: 'customers',
    why: 'Every revenue figure, pipeline value and retention signal is measured against customers. Without one, Avenize cannot compute demand.',
    route: '/app/crm',
    createLabel: 'Add your first customer',
  },
  {
    key: 'deals',
    singular: 'deal',
    plural: 'deals',
    why: 'Pipeline value, conversion rate and sales velocity are all derived from deals. This is what turns a customer list into a forecast.',
    route: '/app/crm',
    createLabel: 'Create your first deal',
  },
  {
    key: 'invoices',
    singular: 'invoice',
    plural: 'invoices',
    why: 'Cash position, receivables, collection period and profitability all read from invoices. Until one exists there is no financial picture to report.',
    route: '/app/finance',
    createLabel: 'Raise your first invoice',
  },
  {
    key: 'tasks',
    singular: 'task',
    plural: 'tasks',
    why: 'Execution signals — workload, follow-through and overdue work — are derived from tasks. They show whether commitments are being kept.',
    route: '/app/tasks',
    createLabel: 'Create your first task',
  },
] as const

/** "1 customer" / "3 customers" — the noun carries the plural, so no suffix. */
const recordPhrase = (count: number, singular: string, plural: string): string =>
  `${count} ${count === 1 ? singular : plural}`

/** Records Avenize already has. Used to tell the user what it does know. */
export interface EvidenceCounts {
  contacts?: number | null
  deals?: number | null
  invoices?: number | null
  tasks?: number | null
}

export interface EvidenceAssessment {
  /** The first missing record in the chain — the highest-value next action. */
  next: EvidenceSignal | null
  /** Records that already exist (what Avenize can already reason about). */
  known: Array<{ signal: EvidenceSignal; count: number }>
  /** Records with no data yet. */
  missing: EvidenceSignal[]
  /** True when nothing in the chain has any data. */
  bare: boolean
}

const countFor = (counts: EvidenceCounts, key: string): number | null => {
  const value = (counts as Record<string, number | null | undefined>)[key]
  return typeof value === 'number' && Number.isFinite(value) ? value : null
}

/**
 * Assess the evidence chain. A `null` count means "not measured" and is
 * treated as missing: an unmeasured record cannot support a claim, and
 * reporting it as present would fabricate evidence (§22).
 */
export function assessEvidence(counts: EvidenceCounts): EvidenceAssessment {
  const known: Array<{ signal: EvidenceSignal; count: number }> = []
  const missing: EvidenceSignal[] = []

  for (const signal of EVIDENCE_CHAIN) {
    const count = countFor(counts, signal.key)
    if (count !== null && count > 0) known.push({ signal, count })
    else missing.push(signal)
  }

  return {
    next: missing[0] ?? null,
    known,
    missing,
    bare: known.length === 0,
  }
}

export interface CommandCenterInput {
  /** Auth/membership still resolving, or the first load in flight. */
  loading?: boolean
  /** A load that genuinely failed (not an empty result). */
  failed?: boolean
  /** Items needing the user's decision right now (approvals, overdue work). */
  attentionCount?: number
  /** Verified recommendations available to act on. */
  recommendationCount?: number
  /** Overall health score, or null when not yet computable. */
  healthScore?: number | null
  counts: EvidenceCounts
}

export interface RecommendedAction {
  label: string
  to: string
  /** Plain description of the effect, shown so the click is not a surprise. */
  effect: string
  /** Why this is the next move rather than some other move. */
  rationale: string
}

export interface CommandCenterState {
  status: CommandCenterStatus
  /** Short, honest label for the state chip. */
  stateLabel: string
  /** One sentence explaining the state in the business's terms. */
  summary: string
  /** What Avenize can currently reason about. */
  knows: string[]
  /** What is missing, and why it matters. */
  gaps: string[]
  /** The single highest-value next action. Never a dead end. */
  action: RecommendedAction
  /** Supporting rows the user can open to inspect the evidence. */
  evidenceRows: Array<{ label: string; detail: string; to: string; count: number | null }>
}

const healthLabel = (score: number): string =>
  score >= 80 ? 'healthy' : score >= 60 ? 'needs attention' : 'at risk'

/**
 * Derive the single explicit state.
 *
 * Ordering is deliberate: a failure outranks empty (an error is not "no data"),
 * loading outranks both (nothing is known yet), and real work outranks a
 * computable score — if something needs the user's decision, that is the state,
 * because a dashboard that says "healthy" while work is pending is misleading.
 */
export function deriveCommandCenterState(input: CommandCenterInput): CommandCenterState {
  const { loading, failed, attentionCount = 0, recommendationCount = 0, healthScore } = input
  const evidence = assessEvidence(input.counts)
  const evidenceRows = EVIDENCE_CHAIN.map(signal => {
    const count = countFor(input.counts, signal.key)
    return {
      label: signal.plural,
      detail: count !== null && count > 0
        ? `${recordPhrase(count, signal.singular, signal.plural)} can be reasoned about`
        : 'No records yet',
      to: signal.route,
      count: count !== null ? count : null,
    }
  })

  const knows = evidence.known.length > 0
    ? evidence.known.map(item => recordPhrase(item.count, item.signal.singular, item.signal.plural))
    : []
  const gaps = evidence.missing.map(signal => `No ${signal.singular} yet — ${signal.why}`)

  const emptyAction: RecommendedAction = evidence.next
    ? {
        label: evidence.next.createLabel,
        to: evidence.next.route,
        effect: `Opens ${evidence.next.route} with a blank form. Nothing is saved until you submit it.`,
        rationale: `${evidence.next.singular} is the earliest missing record — every later signal depends on it.`.replace(/^./, c => c.toUpperCase()),
      }
    : {
        label: 'Review your business intelligence',
        to: '/app/cockpit',
        effect: 'Opens the cockpit with the computed state, diagnoses and recommendations for this business.',
        rationale: 'Your evidence chain is complete, so the next useful step is reading what it says.',
      }

  if (loading) {
    return {
      status: 'loading',
      stateLabel: 'loading',
      summary: 'Avenize is reading your business records. This takes a moment the first time.',
      knows: [],
      gaps: [],
      action: {
        label: 'Reading your business',
        to: '/app',
        effect: 'No action needed — the readings finish on their own.',
        rationale: 'Nothing is wrong; the figures simply have not arrived yet.',
      },
      evidenceRows,
    }
  }

  if (failed) {
    return {
      status: 'error',
      stateLabel: 'unavailable',
      summary: 'Some business intelligence could not be loaded. Your data is intact — this is a read failure, not lost work.',
      knows,
      gaps: [],
      action: {
        label: 'Retry loading',
        to: '/app',
        effect: 'Requests the business intelligence again from the server.',
        rationale: 'The previous attempt failed, so retrying is more useful than exploring a partly loaded view.',
      },
      evidenceRows,
    }
  }

  if (attentionCount > 0) {
    return {
      status: 'attention_required',
      stateLabel: 'needs you',
      summary: `${attentionCount} item${attentionCount === 1 ? '' : 's'} need${attentionCount === 1 ? 's' : ''} your decision before the rest of this picture matters.`,
      knows,
      gaps,
      action: {
        label: 'Open what needs you',
        to: '/app/approvals',
        effect: 'Opens the approval queue showing each pending decision and who raised it.',
        rationale: 'Pending decisions block downstream work, so they come before analysis.',
      },
      evidenceRows,
    }
  }

  if (recommendationCount > 0) {
    return {
      status: 'action_available',
      stateLabel: 'action ready',
      summary: `Avenize found ${recommendationCount} verified recommendation${recommendationCount === 1 ? '' : 's'} in your data and can explain each one.`,
      knows,
      gaps,
      action: {
        label: 'Review the recommendation',
        to: '/app/intelligence',
        effect: 'Opens the recommendation with the underlying evidence and expected impact.',
        rationale: 'A recommendation already backed by your data is more actionable than starting new data capture.',
      },
      evidenceRows,
    }
  }

  if (evidence.bare) {
    return {
      status: 'insufficient_evidence',
      stateLabel: 'no evidence yet',
      summary: "Avenize has your business profile but no business records yet, so it will not report figures it cannot support.",
      knows: knows.length > 0 ? knows : ['Your business profile and its settings'],
      gaps,
      action: emptyAction,
      evidenceRows,
    }
  }

  if (healthScore == null) {
    return {
      status: 'building_picture',
      stateLabel: 'building the picture',
      summary: 'Avenize can read some of your records but not enough to produce a reliable business score yet. Each record you add makes the picture sharper.',
      knows,
      gaps,
      action: emptyAction,
      evidenceRows,
    }
  }

  return {
    status: 'ready',
    stateLabel: healthLabel(healthScore),
    summary: `Business score ${Math.round(healthScore)} out of 100, computed from your own records.`,
    knows,
    gaps,
    action: gaps.length > 0
      ? emptyAction
      : {
          label: 'Review your business intelligence',
          to: '/app/cockpit',
          effect: 'Opens the cockpit with the computed state, diagnoses and recommendations.',
          rationale: 'Every evidence signal is present, so the picture is complete enough to act on.',
        },
    evidenceRows,
  }
}
