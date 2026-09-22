/**
 * Contract tests for the command-centre state machine.
 *
 * The regression these lock down: the dashboard used to collapse every unknown
 * into "building the picture" and then offer the function's generic CTA
 * ("Open CRM") as the next move — the same sentence and the same link for a
 * brand-new business and for one whose intelligence failed to load. Advice has
 * to follow from evidence, so each state is asserted here.
 */
import { describe, expect, it } from 'vitest'
import {
  assessEvidence,
  deriveCommandCenterState,
  EVIDENCE_CHAIN,
} from '../../../src/lib/commandCenterState'

const FULL = { contacts: 3, deals: 2, invoices: 1, tasks: 8 }

describe('assessEvidence', () => {
  it('names the earliest missing record as the next action', () => {
    const a = assessEvidence({ contacts: 0, deals: 0, invoices: 0, tasks: 0 })
    expect(a.next?.key).toBe('contacts')
    expect(a.bare).toBe(true)
  })

  it('advances the next action as earlier records appear', () => {
    // Customer exists but no deal -> the gap to close is the deal, not the
    // customer. The action must follow the chain, not the module list.
    expect(assessEvidence({ contacts: 2, deals: 0, invoices: 0, tasks: 0 }).next?.key).toBe('deals')
    expect(assessEvidence({ contacts: 2, deals: 1, invoices: 0, tasks: 0 }).next?.key).toBe('invoices')
    expect(assessEvidence({ contacts: 2, deals: 1, invoices: 4, tasks: 0 }).next?.key).toBe('tasks')
    expect(assessEvidence(FULL).next).toBeNull()
  })

  it('treats an unmeasured record as missing rather than as present', () => {
    // A null count means "not measured". Reporting it as present would claim
    // evidence that does not exist.
    const a = assessEvidence({ contacts: null, deals: null, invoices: null, tasks: null })
    expect(a.missing).toHaveLength(EVIDENCE_CHAIN.length)
    expect(a.bare).toBe(true)
  })

  it('reports what is known with real counts', () => {
    const a = assessEvidence({ contacts: 4, deals: 0, invoices: 0, tasks: 0 })
    expect(a.known).toEqual([{ signal: EVIDENCE_CHAIN[0], count: 4 }])
    expect(a.bare).toBe(false)
  })
})

describe('deriveCommandCenterState', () => {
  it('returns loading before anything is known', () => {
    const s = deriveCommandCenterState({ loading: true, counts: {} })
    expect(s.status).toBe('loading')
    expect(s.summary).toMatch(/reading your business records/i)
  })

  it('returns error on a genuine read failure and offers a retry', () => {
    // An error is not an empty business. The user must be told their data is
    // intact and given a way out.
    const s = deriveCommandCenterState({ failed: true, counts: FULL, healthScore: 82 })
    expect(s.status).toBe('error')
    expect(s.summary).toMatch(/could not be loaded/i)
    expect(s.summary).toMatch(/intact/i)
    expect(s.action.label).toMatch(/retry/i)
  })

  it('does not let a failure masquerade as insufficient evidence', () => {
    const failed = deriveCommandCenterState({ failed: true, attentionCount: 3, recommendationCount: 2, counts: FULL, healthScore: 90 })
    expect(failed.status).toBe('error')
  })

  it('prioritises work needing a decision over a healthy score', () => {
    // Saying "healthy" while decisions are pending would be misleading.
    const s = deriveCommandCenterState({ attentionCount: 2, counts: FULL, healthScore: 95 })
    expect(s.status).toBe('attention_required')
    expect(s.stateLabel).toBe('needs you')
    expect(s.summary).toMatch(/2 items need your decision/i)
  })

  it('surfaces a verified recommendation when there is no pending work', () => {
    const s = deriveCommandCenterState({ recommendationCount: 3, counts: FULL, healthScore: 70 })
    expect(s.status).toBe('action_available')
    expect(s.action.to).toBe('/app/intelligence')
    expect(s.action.effect).toMatch(/evidence/i)
  })

  it('explains a brand-new business without inventing numbers', () => {
    const s = deriveCommandCenterState({ counts: { contacts: 0, deals: 0, invoices: 0, tasks: 0 } })
    expect(s.status).toBe('insufficient_evidence')
    expect(s.stateLabel).toBe('no evidence yet')
    expect(s.summary).toMatch(/will not report figures it cannot support/i)
    expect(s.action.label).toBe('Add your first customer')
    expect(s.action.to).toBe('/app/crm')
  })

  it('states what it knows and what is missing, with reasons', () => {
    const s = deriveCommandCenterState({ counts: { contacts: 5, deals: 0, invoices: 0, tasks: 0 } })
    expect(s.knows).toContain('5 customers')
    expect(s.gaps.some(g => /no deal yet/i.test(g))).toBe(true)
    // Every gap explains why it matters, not just that it is absent.
    expect(s.gaps.every(g => g.length > 30)).toBe(true)
  })

  it('never produces a dangling article or doubled plural', () => {
    // Regression: the gap copy read "No a deal yet" and the known copy read
    // "5 a customer records" before singular/plural were separated.
    const s = deriveCommandCenterState({ counts: { contacts: 5, deals: 1, invoices: 0, tasks: 1 } })
    for (const k of s.knows) {
      expect(k).not.toMatch(/\bno a\b/i)
      expect(k).not.toMatch(/\b\w+s records?\b/i)
    }
    for (const g of s.gaps) expect(g).not.toMatch(/no a |no an /i)
    // A single record reads as a singular noun.
    expect(s.knows).toContain('1 deal')
  })

  it('never returns the generic module CTA when a specific gap exists', () => {
    // The exact regression: "Open CRM" was offered whenever CRM existed.
    const s = deriveCommandCenterState({ counts: { contacts: 0, deals: 0, invoices: 0, tasks: 0 } })
    expect(s.action.label).not.toMatch(/open crm/i)
    expect(s.action.rationale).toMatch(/earliest missing record/i)
  })

  it('states exactly what clicking will do', () => {
    const s = deriveCommandCenterState({ counts: { contacts: 0, deals: 0, invoices: 0, tasks: 0 } })
    expect(s.action.effect).toMatch(/nothing is saved until you submit/i)
  })

  it('reports ready with the computed score when the chain is complete', () => {
    const s = deriveCommandCenterState({ counts: FULL, healthScore: 84 })
    expect(s.status).toBe('ready')
    expect(s.stateLabel).toBe('healthy')
    expect(s.summary).toMatch(/84/)
  })

  it('bands the health score honestly', () => {
    expect(deriveCommandCenterState({ counts: FULL, healthScore: 45 }).stateLabel).toBe('at risk')
    expect(deriveCommandCenterState({ counts: FULL, healthScore: 65 }).stateLabel).toBe('needs attention')
    expect(deriveCommandCenterState({ counts: FULL, healthScore: 90 }).stateLabel).toBe('healthy')
  })

  it('stays in building_picture when partial data cannot support a score', () => {
    // Distinct from insufficient_evidence: some evidence exists and is being
    // read, there is just not enough of it yet to compute a reliable score.
    const s = deriveCommandCenterState({ counts: { contacts: 2, deals: 1, invoices: 0, tasks: 4 }, healthScore: null })
    expect(s.status).toBe('building_picture')
    expect(s.stateLabel).toBe('building the picture')
    // It must still name the specific gap rather than a generic CTA.
    expect(s.action.to).toBe('/app/finance')
    expect(s.action.label).toMatch(/invoice/i)
  })

  it('distinguishes bare from partial evidence', () => {
    const bare = deriveCommandCenterState({ counts: { contacts: 0, deals: 0, invoices: 0, tasks: 0 } })
    const partial = deriveCommandCenterState({ counts: { contacts: 3, deals: 0, invoices: 0, tasks: 0 }, healthScore: null })
    expect(bare.status).toBe('insufficient_evidence')
    expect(partial.status).toBe('building_picture')
    expect(bare.status).not.toBe(partial.status)
  })

  it('still points at the missing record when ready but a gap remains', () => {
    const s = deriveCommandCenterState({ counts: { contacts: 4, deals: 2, invoices: 1, tasks: 0 }, healthScore: 80 })
    expect(s.status).toBe('ready')
    expect(s.action.to).toBe('/app/tasks')
  })

  it('always produces an action — no dead-end state', () => {
    const cases = [
      { loading: true, counts: {} },
      { failed: true, counts: FULL },
      { attentionCount: 1, counts: FULL },
      { recommendationCount: 1, counts: FULL },
      { counts: {} },
      { counts: FULL, healthScore: 90 },
      { counts: { contacts: 1 }, healthScore: null },
    ]
    for (const c of cases) {
      const s = deriveCommandCenterState(c)
      expect(s.action.to).toMatch(/^\/app/)
      expect(s.action.label.length).toBeGreaterThan(0)
      expect(s.action.effect.length).toBeGreaterThan(0)
      expect(s.action.rationale.length).toBeGreaterThan(0)
    }
  })

  it('exposes every evidence row so the user can inspect the source', () => {
    const s = deriveCommandCenterState({ counts: { contacts: 2, deals: 0, invoices: 0, tasks: 5 } })
    expect(s.evidenceRows).toHaveLength(EVIDENCE_CHAIN.length)
    const contacts = s.evidenceRows.find(r => r.label === 'customers')
    expect(contacts?.count).toBe(2)
    expect(contacts?.detail).toMatch(/2 customers/)
    const deals = s.evidenceRows.find(r => r.label === 'deals')
    expect(deals?.detail).toBe('No records yet')
  })

  it('covers exactly the seven constitutional states', () => {
    const seen = new Set([
      deriveCommandCenterState({ loading: true, counts: {} }).status,
      deriveCommandCenterState({ failed: true, counts: FULL }).status,
      deriveCommandCenterState({ counts: {} }).status,
      deriveCommandCenterState({ counts: { contacts: 1 }, healthScore: null }).status,
      deriveCommandCenterState({ attentionCount: 1, counts: FULL }).status,
      deriveCommandCenterState({ recommendationCount: 1, counts: FULL }).status,
      deriveCommandCenterState({ counts: FULL, healthScore: 80 }).status,
    ])
    expect(seen).toEqual(new Set([
      'loading', 'error', 'insufficient_evidence', 'building_picture',
      'attention_required', 'action_available', 'ready',
    ]))
  })
})
