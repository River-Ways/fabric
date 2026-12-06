/**
 * Avenize Human Business Layer — deterministic domain primitives.
 *
 * This module deliberately contains no database access, fabricated defaults,
 * ranking by revenue alone, or customer-facing relationship labels. Callers
 * must supply tenant-authorized, source-backed observations.
 */

export type WrappedPeriod = 'weekly' | 'monthly' | 'quarterly' | 'yearly'

export type HumanEventKind =
  | 'sale'
  | 'payment'
  | 'customer_acquired'
  | 'customer_returned'
  | 'customer_feedback'
  | 'complaint_resolved'
  | 'commitment_created'
  | 'commitment_fulfilled'
  | 'project_delivered'
  | 'milestone_reached'
  | 'recognition_earned'
  | 'team_contribution'
  | 'partnership_started'

export type HumanEventVisibility = 'internal' | 'customer_shareable' | 'public_shareable'

export interface HumanBusinessEvent {
  id: string
  businessId: string
  kind: HumanEventKind
  occurredAt: string
  sourceRef: string
  verified: boolean
  visibility: HumanEventVisibility
  personId?: string | null
  amountMinor?: number | null
  currency?: string | null
  metadata?: Record<string, string | number | boolean | null>
}

export interface PeriodWindow {
  period: WrappedPeriod
  startAt: string
  endAt: string
  timezone: string
}

export interface WrappedSummary {
  period: WrappedPeriod
  startAt: string
  endAt: string
  timezone: string
  verifiedEventCount: number
  unverifiedEventCount: number
  peopleCount: number
  totalsByKind: Partial<Record<HumanEventKind, number>>
  financialTotalsMinorByKind: Partial<Record<HumanEventKind, Record<string, number>>>
  sourceCoverage: 'verified-events-present' | 'no-verified-events'
  shareableEventIds: string[]
}

const isValidDate = (value: string): boolean => Number.isFinite(Date.parse(value))

/** Include the start instant and exclude the end instant to avoid double counts. */
export function selectPeriodEvents(
  events: HumanBusinessEvent[],
  window: PeriodWindow,
  businessId: string,
): HumanBusinessEvent[] {
  if (!isValidDate(window.startAt) || !isValidDate(window.endAt)) {
    throw new Error('Period boundaries must be valid ISO date-time values.')
  }
  if (Date.parse(window.startAt) >= Date.parse(window.endAt)) {
    throw new Error('Period start must be earlier than period end.')
  }
  if (!window.timezone.trim()) throw new Error('A business timezone is required.')

  return events.filter((event) => {
    const occurred = Date.parse(event.occurredAt)
    return event.businessId === businessId
      && isValidDate(event.occurredAt)
      && occurred >= Date.parse(window.startAt)
      && occurred < Date.parse(window.endAt)
  })
}

export function buildWrappedSummary(
  events: HumanBusinessEvent[],
  window: PeriodWindow,
  businessId: string,
): WrappedSummary {
  const selected = selectPeriodEvents(events, window, businessId)
  const verified = selected.filter((event) => event.verified && event.sourceRef.trim().length > 0)
  const totalsByKind: Partial<Record<HumanEventKind, number>> = {}
  const financialTotalsMinorByKind: Partial<Record<HumanEventKind, Record<string, number>>> = {}
  const people = new Set<string>()

  for (const event of verified) {
    totalsByKind[event.kind] = (totalsByKind[event.kind] ?? 0) + 1
    if (event.personId) people.add(event.personId)
    if (typeof event.amountMinor === 'number' && Number.isFinite(event.amountMinor)) {
      const currency = event.currency?.trim().toUpperCase()
      if (currency) {
        const kindTotals = financialTotalsMinorByKind[event.kind] ?? {}
        kindTotals[currency] = (kindTotals[currency] ?? 0) + event.amountMinor
        financialTotalsMinorByKind[event.kind] = kindTotals
      }
    }
  }

  return {
    period: window.period,
    startAt: window.startAt,
    endAt: window.endAt,
    timezone: window.timezone,
    verifiedEventCount: verified.length,
    unverifiedEventCount: selected.length - verified.length,
    peopleCount: people.size,
    totalsByKind,
    financialTotalsMinorByKind,
    sourceCoverage: verified.length > 0 ? 'verified-events-present' : 'no-verified-events',
    shareableEventIds: verified
      .filter((event) => event.visibility !== 'internal')
      .map((event) => event.id),
  }
}

export type RelationshipState =
  | 'active'
  | 'needs-care'
  | 'at-risk'
  | 'twilight'
  | 'ended'
  | 'do-not-contact'
  | 'unknown'

export interface RelationshipObservation {
  lastMeaningfulInteractionAt?: string | null
  unresolvedComplaintCount: number
  endedAt?: string | null
  communicationOptOut: boolean
}

export interface RelationshipThresholds {
  atRiskAfterDays: number
  twilightAfterDays: number
}

export interface RelationshipAssessment {
  state: RelationshipState
  inactiveDays: number | null
  internalOnly: true
  reasons: string[]
}

/**
 * Twilight is an internal workflow signal only. It must never be exposed as a
 * customer label, used to deny service, or treated as a person's worth.
 */
export function assessRelationship(
  observation: RelationshipObservation,
  asOf: string,
  thresholds: RelationshipThresholds = { atRiskAfterDays: 30, twilightAfterDays: 60 },
): RelationshipAssessment {
  const reasons: string[] = []
  if (!isValidDate(asOf)) throw new Error('Assessment date must be valid.')
  if (thresholds.atRiskAfterDays < 0 || thresholds.twilightAfterDays < thresholds.atRiskAfterDays) {
    throw new Error('Relationship thresholds must be non-negative and twilight must not precede at-risk.')
  }
  if (observation.communicationOptOut) {
    return { state: 'do-not-contact', inactiveDays: null, internalOnly: true, reasons: ['Communication preference is opted out.'] }
  }
  if (observation.endedAt) {
    return { state: 'ended', inactiveDays: null, internalOnly: true, reasons: ['Relationship has an authoritative end date.'] }
  }
  if (!observation.lastMeaningfulInteractionAt || !isValidDate(observation.lastMeaningfulInteractionAt)) {
    return { state: 'unknown', inactiveDays: null, internalOnly: true, reasons: ['No verified meaningful interaction date is available.'] }
  }

  const elapsed = Date.parse(asOf) - Date.parse(observation.lastMeaningfulInteractionAt)
  if (elapsed < 0) {
    return { state: 'unknown', inactiveDays: null, internalOnly: true, reasons: ['Last interaction is later than the assessment date.'] }
  }
  const inactiveDays = Math.floor(elapsed / 86_400_000)

  if (observation.unresolvedComplaintCount > 0) {
    reasons.push('An unresolved customer concern needs human attention.')
    return { state: 'needs-care', inactiveDays, internalOnly: true, reasons }
  }
  if (inactiveDays >= thresholds.twilightAfterDays) {
    reasons.push('Meaningful engagement has been quiet beyond the configured twilight threshold.')
    return { state: 'twilight', inactiveDays, internalOnly: true, reasons }
  }
  if (inactiveDays >= thresholds.atRiskAfterDays) {
    reasons.push('Meaningful engagement is below the configured healthy interval.')
    return { state: 'at-risk', inactiveDays, internalOnly: true, reasons }
  }
  return { state: 'active', inactiveDays, internalOnly: true, reasons: ['Recent meaningful engagement is recorded.'] }
}

export interface StreakDay {
  /** Business-local calendar date in YYYY-MM-DD form. */
  date: string
  isOperatingDay: boolean
  observed: boolean
  targetMet: boolean
}

export interface StreakResult {
  current: number
  longest: number
  currentStartDate: string | null
  longestStartDate: string | null
  longestEndDate: string | null
  incompleteDates: string[]
}

/**
 * Streaks advance only on observed operating days. The caller must provide
 * the complete expected operating-day calendar through asOfDate; missing
 * observations are materialized as incomplete and stop current-streak claims.
 */
export function calculateBusinessStreak(days: StreakDay[], asOfDate: string, expectedOperatingDates: string[]): StreakResult {
  const datePattern = /^\d{4}-\d{2}-\d{2}$/
  if (!datePattern.test(asOfDate)) throw new Error('asOfDate must use YYYY-MM-DD.')
  const unique = new Map<string, StreakDay>()
  for (const day of days) {
    if (!datePattern.test(day.date)) throw new Error(`Invalid streak date: ${day.date}`)
    if (unique.has(day.date)) throw new Error(`Duplicate streak date: ${day.date}`)
    unique.set(day.date, day)
  }

  const expected = [...new Set(expectedOperatingDates)].sort()
  if (expected.length !== expectedOperatingDates.length) throw new Error('Expected operating dates must be unique.')
  for (const date of expected) {
    if (!datePattern.test(date)) throw new Error(`Invalid expected operating date: ${date}`)
  }
  const operating = expected.filter((date) => date <= asOfDate).map((date) => unique.get(date) ?? {
    date, isOperatingDay: true, observed: false, targetMet: false,
  })
  const incompleteDates = operating.filter((day) => !day.observed).map((day) => day.date)
  let longest = 0
  let longestStartDate: string | null = null
  let longestEndDate: string | null = null
  let run = 0
  let runStart: string | null = null

  for (const day of operating) {
    if (!day.observed || !day.targetMet) {
      run = 0
      runStart = null
      continue
    }
    if (run === 0) runStart = day.date
    run += 1
    if (run > longest) {
      longest = run
      longestStartDate = runStart
      longestEndDate = day.date
    }
  }

  let current = 0
  let currentStartDate: string | null = null
  for (let index = operating.length - 1; index >= 0; index -= 1) {
    const day = operating[index]
    if (!day.observed || !day.targetMet) break
    current += 1
    currentStartDate = day.date
  }

  return { current, longest, currentStartDate, longestStartDate, longestEndDate, incompleteDates }
}

export type RecognitionKind =
  | 'star-client'
  | 'loyal-star'
  | 'rising-star'
  | 'comeback-star'
  | 'referral-ambassador'
  | 'star-employee'
  | 'star-supplier'
  | 'star-partner'

export interface RecognitionEvidence {
  id: string
  businessId: string
  personId: string
  kind: RecognitionKind
  periodStart: string
  periodEnd: string
  evidenceRefs: string[]
  criteriaSummary: string
  verified: boolean
  personConsent: boolean
  shareLevel: 'private' | 'business' | 'public'
}

export interface RecognitionDecision {
  eligible: boolean
  reason: string
}

/** No recognition is generated from a score alone or without attributable evidence. */
export function evaluateRecognition(evidence: RecognitionEvidence): RecognitionDecision {
  if (!evidence.businessId || !evidence.personId) return { eligible: false, reason: 'A business and person identity are required.' }
  if (!evidence.verified || evidence.evidenceRefs.length === 0) return { eligible: false, reason: 'Verified supporting evidence is required.' }
  if (!evidence.criteriaSummary.trim()) return { eligible: false, reason: 'Transparent recognition criteria are required.' }
  if (!isValidDate(evidence.periodStart) || !isValidDate(evidence.periodEnd) || Date.parse(evidence.periodStart) >= Date.parse(evidence.periodEnd)) {
    return { eligible: false, reason: 'A valid recognition period is required.' }
  }
  if (evidence.shareLevel !== 'private' && !evidence.personConsent) {
    return { eligible: false, reason: 'Consent is required before sharing recognition.' }
  }
  return { eligible: true, reason: 'Recognition is supported by verified evidence and permitted sharing preferences.' }
}


export type CommitmentLifecycle = 'open' | 'fulfilled' | 'cancelled'
export type CommitmentState = 'upcoming' | 'due-today' | 'overdue' | 'fulfilled' | 'cancelled' | 'unknown'

export interface HumanCommitment {
  id: string
  businessId: string
  ownerId: string
  title: string
  dueAt: string
  lifecycle: CommitmentLifecycle
  completedAt?: string | null
  sourceRef: string
  verified: boolean
}

export interface PromiseKeeperAssessment {
  state: CommitmentState
  requiresAttention: boolean
  reason: string
}

/** Surface missed promises as work to resolve, never as an automated apology or message. */
export function assessCommitment(commitment: HumanCommitment, asOf: string, timezone: string): PromiseKeeperAssessment {
  if (!isValidDate(asOf) || !isValidDate(commitment.dueAt) || !commitment.verified || !commitment.sourceRef.trim() || !timezone.trim()) {
    return { state: 'unknown', requiresAttention: false, reason: 'A verified commitment with valid dates and a source reference is required.' }
  }
  if (commitment.lifecycle === 'cancelled') {
    return { state: 'cancelled', requiresAttention: false, reason: 'The commitment was cancelled.' }
  }
  if (commitment.lifecycle === 'fulfilled') {
    if (!commitment.completedAt || !isValidDate(commitment.completedAt)) {
      return { state: 'unknown', requiresAttention: false, reason: 'Fulfilment has no valid completion timestamp.' }
    }
    return { state: 'fulfilled', requiresAttention: false, reason: 'The commitment is recorded as fulfilled.' }
  }
  const due = Date.parse(commitment.dueAt)
  const now = Date.parse(asOf)
  let dueDay: string
  let currentDay: string
  try {
    dueDay = new Intl.DateTimeFormat('en-CA', { timeZone: timezone, year: 'numeric', month: '2-digit', day: '2-digit' }).format(new Date(due))
    currentDay = new Intl.DateTimeFormat('en-CA', { timeZone: timezone, year: 'numeric', month: '2-digit', day: '2-digit' }).format(new Date(now))
  } catch {
    return { state: 'unknown', requiresAttention: false, reason: 'The business timezone is invalid.' }
  }
  if (due < now && dueDay !== currentDay) {
    return { state: 'overdue', requiresAttention: true, reason: 'The commitment is past its due date and needs owner review.' }
  }
  if (dueDay === currentDay) {
    return { state: 'due-today', requiresAttention: true, reason: 'The commitment is due today.' }
  }
  return { state: 'upcoming', requiresAttention: false, reason: 'The commitment is not yet due.' }
}

export interface AvenizeMoment {
  id: string
  businessId: string
  kind: HumanEventKind
  occurredAt: string
  sourceRef: string
  personId: string | null
  visibility: HumanEventVisibility
}

/** Avenize Moments is a verified timeline projection, not a second event store. */
export function buildAvenizeMoments(events: HumanBusinessEvent[], businessId: string): AvenizeMoment[] {
  return events
    .filter((event) => event.businessId === businessId && event.verified && event.sourceRef.trim().length > 0 && isValidDate(event.occurredAt))
    .map((event) => ({
      id: event.id,
      businessId: event.businessId,
      kind: event.kind,
      occurredAt: event.occurredAt,
      sourceRef: event.sourceRef,
      personId: event.personId ?? null,
      visibility: event.visibility,
    }))
    .sort((a, b) => Date.parse(b.occurredAt) - Date.parse(a.occurredAt))
}


/** Convert a business-local calendar date at midnight to an absolute instant.
 * Iterative offset correction handles timezone offsets and daylight-saving
 * transitions without assuming a fixed UTC offset.
 */
function businessMidnightUtc(date: string, timezone: string): string {
  const [year, month, day] = date.split('-').map(Number)
  const target = Date.UTC(year, month - 1, day, 0, 0, 0)
  const formatter = new Intl.DateTimeFormat('en-GB', {
    timeZone: timezone, year: 'numeric', month: '2-digit', day: '2-digit',
    hour: '2-digit', minute: '2-digit', second: '2-digit', hourCycle: 'h23',
  })
  let candidate = target
  for (let attempt = 0; attempt < 4; attempt += 1) {
    const parts = Object.fromEntries(formatter.formatToParts(new Date(candidate)).map(part => [part.type, part.value]))
    const represented = Date.UTC(Number(parts.year), Number(parts.month) - 1, Number(parts.day),
      Number(parts.hour), Number(parts.minute), Number(parts.second))
    const correction = target - represented
    candidate += correction
    if (correction === 0) break
  }
  return new Date(candidate).toISOString()
}

function addCalendarDays(date: string, days: number): string {
  const [year, month, day] = date.split('-').map(Number)
  const value = new Date(Date.UTC(year, month - 1, day + days))
  return value.toISOString().slice(0, 10)
}

/** Build current period boundaries in the business timezone, not the device timezone. */
export function getPeriodWindow(
  anchorAt: string,
  period: WrappedPeriod,
  timezone: string,
  weekStartsOn = 1,
): PeriodWindow {
  if (!isValidDate(anchorAt)) throw new Error('The period anchor must be a valid date-time.')
  if (!timezone.trim()) throw new Error('A business timezone is required.')
  if (!Number.isInteger(weekStartsOn) || weekStartsOn < 0 || weekStartsOn > 6) {
    throw new Error('weekStartsOn must be an integer from 0 (Sunday) to 6 (Saturday).')
  }

  let localDate: string
  try {
    localDate = new Intl.DateTimeFormat('en-CA', {
      timeZone: timezone, year: 'numeric', month: '2-digit', day: '2-digit',
    }).format(new Date(anchorAt))
  } catch {
    throw new Error('A valid IANA business timezone is required.')
  }
  // en-CA is expected to produce YYYY-MM-DD; normalize defensively via parts.
  const parts = new Intl.DateTimeFormat('en-GB', {
    timeZone: timezone, year: 'numeric', month: '2-digit', day: '2-digit',
  }).formatToParts(new Date(anchorAt))
  const partMap = Object.fromEntries(parts.map(part => [part.type, part.value]))
  localDate = `${partMap.year}-${partMap.month}-${partMap.day}`
  const [year, month, day] = localDate.split('-').map(Number)
  let startDate: string
  let endDate: string

  if (period === 'weekly') {
    const weekday = new Date(Date.UTC(year, month - 1, day)).getUTCDay()
    startDate = addCalendarDays(localDate, -((weekday - weekStartsOn + 7) % 7))
    endDate = addCalendarDays(startDate, 7)
  } else if (period === 'monthly') {
    startDate = `${year}-${String(month).padStart(2, '0')}-01`
    const nextMonth = new Date(Date.UTC(year, month, 1))
    endDate = nextMonth.toISOString().slice(0, 10)
  } else if (period === 'quarterly') {
    const firstMonth = Math.floor((month - 1) / 3) * 3 + 1
    startDate = `${year}-${String(firstMonth).padStart(2, '0')}-01`
    const nextQuarter = new Date(Date.UTC(year, firstMonth - 1 + 3, 1))
    endDate = nextQuarter.toISOString().slice(0, 10)
  } else {
    startDate = `${year}-01-01`
    endDate = `${year + 1}-01-01`
  }

  return {
    period,
    startAt: businessMidnightUtc(startDate, timezone),
    endAt: businessMidnightUtc(endDate, timezone),
    timezone,
  }
}


/** Minimal canonical adapter for the existing business_events ledger.
 * Explicit source metadata or successfully processed, non-AI ledger provenance
 * is required before an event can contribute to verified Wrapped evidence.
 * No second event store is introduced.
 */
export interface CanonicalBusinessEventRow {
  id: string
  business_id: string
  event_type: string
  occurred_at: string
  entity_id?: string | null
  payload?: Record<string, unknown> | null
  source?: string | null
  processed?: boolean | null
  processing_error?: string | null
  confidence?: number | null
}

const canonicalKindByEventType: Record<string, HumanEventKind> = {
  DealWon: 'sale',
  InvoiceCreated: 'sale',
  PaymentReceived: 'payment',
  CustomerCreated: 'customer_acquired',
  CustomerReturned: 'customer_returned',
  CustomerFeedbackReceived: 'customer_feedback',
  ComplaintResolved: 'complaint_resolved',
  TaskCreated: 'commitment_created',
  TaskCompleted: 'commitment_fulfilled',
  ProjectDelivered: 'project_delivered',
  MilestoneReached: 'milestone_reached',
}

function finiteMinorAmount(value: unknown): number | null {
  if (typeof value === 'number' && Number.isSafeInteger(value)) return value
  if (typeof value === 'string' && /^-?\d+$/.test(value)) {
    const parsed = Number(value)
    return Number.isSafeInteger(parsed) ? parsed : null
  }
  return null
}

/** Adapt existing ledger rows without upgrading inferred data into verified evidence. */
export function adaptCanonicalBusinessEvents(rows: CanonicalBusinessEventRow[]): HumanBusinessEvent[] {
  return rows.flatMap((row) => {
    const kind = canonicalKindByEventType[row.event_type]
    if (!kind || !row.id || !row.business_id || !isValidDate(row.occurred_at)) return []
    const payload = row.payload ?? {}
    // Explicit evidence metadata wins. Otherwise, the canonical event ledger
    // itself is evidence only after successful processing from a non-AI source.
    // AI-gateway events remain unverified until a human or authoritative
    // downstream record confirms them; an event's existence alone is not proof.
    const explicitSourceRef = typeof payload.source_ref === 'string' ? payload.source_ref.trim() : ''
    const trustedLedgerSource = ['staff', 'system', 'automation', 'integration'].includes(row.source ?? '')
    const processedLedgerEvidence = row.processed === true
      && !row.processing_error?.trim()
      && trustedLedgerSource
      && (row.confidence == null || row.confidence >= 0.8)
    const explicitVerified = payload.verified === true && explicitSourceRef.length > 0
    const verified = explicitVerified || processedLedgerEvidence
    const sourceRef = explicitVerified ? explicitSourceRef : (processedLedgerEvidence ? `business_events:${row.id}` : '')
    const amountMinor = finiteMinorAmount(payload.amount_minor)
    const currency = typeof payload.currency === 'string' ? payload.currency.trim().toUpperCase() : null
    const personId = typeof payload.person_id === 'string' ? payload.person_id : null
    return [{
      id: row.id,
      businessId: row.business_id,
      kind,
      occurredAt: row.occurred_at,
      sourceRef: verified ? sourceRef : '',
      verified,
      visibility: 'internal' as const,
      personId,
      amountMinor,
      currency,
      metadata: { canonicalEventType: row.event_type },
    }]
  })
}


export interface WrappedComparison {
  verifiedEventCount: { current: number; previous: number; change: number; changePercent: number | null }
  peopleCount: { current: number; previous: number; change: number; changePercent: number | null }
  financialTotalsMinorByKind: Partial<Record<HumanEventKind, Record<string, {
    current: number
    previous: number
    change: number
    changePercent: number | null
  }>>>
  comparablePeriod: boolean
}

function metricChange(current: number, previous: number) {
  return {
    current,
    previous,
    change: current - previous,
    changePercent: previous === 0 ? null : ((current - previous) / Math.abs(previous)) * 100,
  }
}

/**
 * Compare two summaries without mixing currencies or implying growth from an
 * unavailable baseline. The caller must supply adjacent, equal-length periods.
 */
export function compareWrappedSummaries(
  current: WrappedSummary,
  previous: WrappedSummary,
): WrappedComparison {
  const currentStart = Date.parse(current.startAt)
  const currentEnd = Date.parse(current.endAt)
  const previousStart = Date.parse(previous.startAt)
  const previousEnd = Date.parse(previous.endAt)
  const currentDuration = currentEnd - currentStart
  const previousDuration = previousEnd - previousStart
  const comparablePeriod = Number.isFinite(currentStart)
    && Number.isFinite(currentEnd)
    && Number.isFinite(previousStart)
    && Number.isFinite(previousEnd)
    && currentDuration > 0
    && previousDuration > 0
    && currentDuration === previousDuration
    && previousEnd === currentStart
    && current.period === previous.period
    && current.timezone === previous.timezone

  if (!comparablePeriod) {
    throw new Error('Wrapped summaries must be adjacent, equal-length periods with matching period and timezone.')
  }

  const financialTotalsMinorByKind: WrappedComparison['financialTotalsMinorByKind'] = {}
  const kinds = new Set([
    ...Object.keys(current.financialTotalsMinorByKind),
    ...Object.keys(previous.financialTotalsMinorByKind),
  ] as HumanEventKind[])

  for (const kind of kinds) {
    const currencies = new Set([
      ...Object.keys(current.financialTotalsMinorByKind[kind] ?? {}),
      ...Object.keys(previous.financialTotalsMinorByKind[kind] ?? {}),
    ])
    const values: Record<string, ReturnType<typeof metricChange>> = {}
    for (const currency of currencies) {
      const currentValue = current.financialTotalsMinorByKind[kind]?.[currency] ?? 0
      const previousValue = previous.financialTotalsMinorByKind[kind]?.[currency] ?? 0
      values[currency] = metricChange(currentValue, previousValue)
    }
    if (currencies.size) financialTotalsMinorByKind[kind] = values
  }

  return {
    verifiedEventCount: metricChange(current.verifiedEventCount, previous.verifiedEventCount),
    peopleCount: metricChange(current.peopleCount, previous.peopleCount),
    financialTotalsMinorByKind,
    comparablePeriod,
  }
}
