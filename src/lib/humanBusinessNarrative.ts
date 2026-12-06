import type { HumanBusinessEvent, WrappedSummary } from './humanBusinessLayer'

export type WrappedStoryCardKind = 'opening' | 'people' | 'moment' | 'coverage' | 'closing'

export interface WrappedStoryCard {
  kind: WrappedStoryCardKind
  title: string
  body: string
  metric: string | null
  evidenceEventIds: string[]
  shareable: boolean
}

export interface WrappedStory {
  period: WrappedSummary['period']
  startAt: string
  endAt: string
  timezone: string
  confidence: 'verified-activity' | 'insufficient-verified-activity'
  cards: WrappedStoryCard[]
  shareableEventIds: string[]
}

/**
 * Turn a verified Wrapped summary into a compact, human-readable story.
 * This is a projection only: it does not invent milestones, infer sentiment,
 * estimate money, or treat missing observations as zero activity.
 */
export function buildWrappedStory(
  summary: WrappedSummary,
  events: HumanBusinessEvent[],
  businessId: string,
): WrappedStory {
  if (!businessId.trim() || !Number.isFinite(Date.parse(summary.startAt))
    || !Number.isFinite(Date.parse(summary.endAt))
    || Date.parse(summary.startAt) >= Date.parse(summary.endAt)) {
    throw new Error('A business ID and valid half-open period window are required.')
  }
  const selected = events.filter((event) => {
    const instant = Date.parse(event.occurredAt)
    return event.businessId === businessId
      && Number.isFinite(instant)
      && instant >= Date.parse(summary.startAt)
      && instant < Date.parse(summary.endAt)
  })
  const inWindow = selected.filter((event) => event.verified && Boolean(event.sourceRef.trim()))
  const unverifiedCount = selected.length - inWindow.length
  const peopleCount = new Set(inWindow.map((event) => event.personId).filter((id): id is string => Boolean(id))).size
  const verifiedIds = new Set(inWindow.map((event) => event.id))
  const shareableEventIds = summary.shareableEventIds.filter((id) => inWindow.some((event) => event.id === id && event.visibility !== 'internal'))
  const cards: WrappedStoryCard[] = []

  if (inWindow.length === 0) {
    cards.push({
      kind: 'opening',
      title: 'Your story is still taking shape',
      body: 'There is not enough verified activity in this period to create a business recap yet. Connect or record activity in your existing workflows; Avenize will only tell the story the evidence supports.',
      metric: null,
      evidenceEventIds: [],
      shareable: false,
    })
    cards.push({
      kind: 'coverage',
      title: 'What this means',
      body: unverifiedCount > 0
        ? `${unverifiedCount} recorded item(s) still need verification before they can appear in your recap.`
        : 'No verified source activity was available for this period. This is not a judgement about business performance.',
      metric: null,
      evidenceEventIds: [],
      shareable: false,
    })
    return {
      period: summary.period,
      startAt: summary.startAt,
      endAt: summary.endAt,
      timezone: summary.timezone,
      confidence: 'insufficient-verified-activity',
      cards,
      shareableEventIds: [],
    }
  }

  cards.push({
    kind: 'opening',
    title: 'A period shaped by real work',
    body: `Avenize found ${inWindow.length} verified event(s) in this period, drawn from recorded business activity.`,
    metric: String(inWindow.length),
    evidenceEventIds: inWindow.map((event) => event.id),
    shareable: shareableEventIds.length > 0,
  })

  if (peopleCount > 0) {
    cards.push({
      kind: 'people',
      title: 'People were part of the progress',
      body: `The recorded activity involved ${peopleCount} distinct people. This counts linked people, not customer satisfaction or relationship quality.`,
      metric: String(peopleCount),
      evidenceEventIds: inWindow.filter((event) => event.personId).map((event) => event.id),
      shareable: false,
    })
  }

  const counts = new Map<string, string[]>()
  for (const event of inWindow) {
    const ids = counts.get(event.kind) ?? []
    ids.push(event.id)
    counts.set(event.kind, ids)
  }
  const leadingKind = [...counts.entries()].sort((a, b) => b[1].length - a[1].length || a[0].localeCompare(b[0]))[0]
  if (leadingKind) {
    const label = leadingKind[0].replaceAll('_', ' ')
    cards.push({
      kind: 'moment',
      title: 'The work that showed up most',
      body: `${label.charAt(0).toUpperCase() + label.slice(1)} was the most frequently recorded verified activity in this period.`,
      metric: String(leadingKind[1].length),
      evidenceEventIds: leadingKind[1],
      shareable: leadingKind[1].some((id) => shareableEventIds.includes(id)),
    })
  }

  if (unverifiedCount > 0) {
    cards.push({
      kind: 'coverage',
      title: 'A note on completeness',
      body: `${unverifiedCount} recorded item(s) were excluded because their evidence is not yet verified.`,
      metric: String(unverifiedCount),
      evidenceEventIds: [],
      shareable: false,
    })
  }

  cards.push({
    kind: 'closing',
    title: 'Keep building on what is real',
    body: 'This recap reflects recorded activity only. It does not estimate revenue, rank people, or infer how anyone feels.',
    metric: null,
    evidenceEventIds: [],
    shareable: false,
  })

  return {
    period: summary.period,
    startAt: summary.startAt,
    endAt: summary.endAt,
    timezone: summary.timezone,
    confidence: 'verified-activity',
    cards,
    shareableEventIds,
  }
}
