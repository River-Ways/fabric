// Governance assistant — deterministic routing contract (no hallucination
// allowed; every query maps via ROUTES against registries/feed data).
//
// What is under test here is ROUTING: query -> rule id -> answer derived from
// the loaded context, plus the honest "I don't know" fallback. It is NOT the
// RPC path. `askGovernance()` always calls `loadContext()`, which issues five
// `is_riverways_admin()` guard RPCs per call against `placeholder.supabase.co`
// when no VITE_SUPABASE_URL is configured — measured 5 real HTTPS requests per
// question. That makes a unit test hostage to DNS/egress latency, so the feed
// layer is mocked here with fixtures. The real RPC/RLS path stays covered by
// tests/database and the operational e2e suites, which run against postgres.
import { describe, it, expect, vi, beforeEach } from 'vitest'
import { askGovernance } from '../../../src/lib/governanceAssistant'
import {
  getIncidents,
  getAutonomyFeed,
  getDecisionsFeed,
  getSelfHealth,
  searchAudit,
} from '../../../src/lib/governanceControl'

vi.mock('../../../src/lib/governanceControl', async (importOriginal) => {
  const actual = await importOriginal<typeof import('../../../src/lib/governanceControl')>()
  return {
    ...actual, // keep the pure helpers (sortedIncidents, ladder) real
    getIncidents: vi.fn(),
    getAutonomyFeed: vi.fn(),
    getDecisionsFeed: vi.fn(),
    getSelfHealth: vi.fn(),
    searchAudit: vi.fn(),
  }
})

// Deterministic fixtures: non-empty on purpose, so every assertion below reads
// data back out of the answer. A routing or rendering regression changes the
// string; a vacuous "always passes" assertion would not.
const OPEN_P0 = {
  id: 'inc-1', incident_key: 'IK-1', component: 'billing', severity: 'P0' as const,
  status: 'INVESTIGATING' as const, description: 'Payment webhook retries dropped',
  impact: 'charges not retried', root_cause: null, detected_at: '2026-10-25T00:00:00Z',
  resolved_at: null,
}
const RESOLVED_P2 = {
  id: 'inc-2', incident_key: 'IK-2', component: 'ui', severity: 'P2' as const,
  status: 'RESOLVED' as const, description: 'stale badge', impact: null,
  root_cause: null, detected_at: '2026-10-24T00:00:00Z', resolved_at: '2026-10-24T01:00:00Z',
}
const QUEUED_ACTION = {
  id: 'act-1', action: 'refresh-integrity-scan', level: 1, status: 'queued' as const,
  attempts: 0, max_attempts: 3, last_error: null, queued_at: '2026-10-25T00:00:00Z',
  policy: {},
}
const SUCCEEDED_ACTION = {
  id: 'act-2', action: 'regenerate-derived-manifests', level: 2, status: 'succeeded' as const,
  attempts: 1, max_attempts: 2, last_error: null, queued_at: '2026-10-25T00:00:00Z',
  policy: {},
}
const PENDING_DECISION = {
  id: 'dec-1', title: 'Rotate the signing key', risk: 'high' as const,
  reason: 'rotation window closed', proposed_action: null, impact: null,
  rollback_available: true, status: 'pending' as const,
  created_at: '2026-10-25T00:00:00Z',
}
const AUDIT_ROWS = [
  { id: 'a1', actor: 'ADMIN', actor_id: null, action: 'plan.approve', target: 'p1',
    before_state: null, after_state: null, result: 'success' as const, risk: 'high',
    created_at: '2026-10-25T00:00:00Z' },
  { id: 'a2', actor: 'SYSTEM', actor_id: null, action: 'integrity.scan', target: null,
    before_state: null, after_state: null, result: 'success' as const, risk: 'low',
    created_at: '2026-10-25T00:01:00Z' },
]

beforeEach(() => {
  vi.mocked(getIncidents).mockResolvedValue([OPEN_P0, RESOLVED_P2])
  vi.mocked(getAutonomyFeed).mockResolvedValue([QUEUED_ACTION, SUCCEEDED_ACTION])
  vi.mocked(getDecisionsFeed).mockResolvedValue([PENDING_DECISION])
  vi.mocked(getSelfHealth).mockResolvedValue({ authorized: true, status: 'DEGRADED' })
  vi.mocked(searchAudit).mockResolvedValue(AUDIT_ROWS)
})

describe('governance assistant routing', () => {
  it('routes governance keywords through ROUTES and reports fired rule', async () => {
    const hits = [
      { q: 'How many incidents broke today?', id: 'incidents.top' },
      { q: 'show autonomy queue', id: 'autonomy.queue' },
      { q: 'any pending human decisions?', id: 'decisions.pending' },
      { q: 'audit log', id: 'audit.answer' },
      { q: 'governance health status', id: 'self.health' },
      { q: 'how many constitution rules?', id: 'index.registry' },
    ]
    for (const h of hits) {
      const out = await askGovernance(h.q)
      expect(out.confidence).toBe('grounded')
      expect(out.fired[0]).toBe(h.id)
      expect(out.fired).toHaveLength(1) // one rule wins; no double-claiming
    }
  })

  it('derives every answer from the loaded context, not from a template', async () => {
    const incidents = await askGovernance('How many incidents broke today?')
    expect(incidents.answer).toContain('1 open incident(s)')
    expect(incidents.answer).toContain('Top severity: P0')
    expect(incidents.matches).toHaveLength(1) // RESOLVED is filtered out

    const autonomy = await askGovernance('show autonomy queue')
    expect(autonomy.answer).toContain('1 queued, 1 repaired')

    const decisions = await askGovernance('any pending human decisions?')
    expect(decisions.answer).toContain('1 decision(s) need your authority')

    const audit = await askGovernance('audit log')
    expect(audit.answer).toContain('2 audit entries')

    const health = await askGovernance('governance health status')
    expect(health.answer).toBe('Governance self-health is DEGRADED.')
  })

  it('routes discriminate: a governance query never fires an unrelated rule', async () => {
    // Negative control in-test: if the patterns became loose enough for one
    // query to match two rules, `fired` would grow or change identity here.
    const autonomy = await askGovernance('show autonomy queue')
    expect(autonomy.fired).not.toContain('incidents.top')
    const incidents = await askGovernance('How many incidents broke today?')
    expect(incidents.fired).not.toContain('autonomy.queue')
    expect(incidents.fired).not.toContain('audit.answer')
  })

  it('unmatched query answers "I don\'t know" instead of fabricating', async () => {
    const out = await askGovernance('summarize unrelated colour theory')
    expect(out.confidence).toBe('guided')
    expect(out.fired).toHaveLength(0)
    expect(out.answer).toContain("I don't know")
  })

  it('fails closed when a feed errors: no fabricated data, routing still honest', async () => {
    // guard() denies / RPC errors resolve to empty feeds, never to invented rows.
    vi.mocked(getIncidents).mockResolvedValue([])
    vi.mocked(getAutonomyFeed).mockResolvedValue([])
    vi.mocked(getDecisionsFeed).mockResolvedValue([])
    vi.mocked(getSelfHealth).mockResolvedValue(null as never)
    vi.mocked(searchAudit).mockResolvedValue([])

    const incidents = await askGovernance('How many incidents broke today?')
    expect(incidents.answer).toContain('No open incidents.')
    expect(incidents.matches).toHaveLength(0)

    const health = await askGovernance('governance health status')
    expect(health.answer).toBe('Governance self-health is UNKNOWN.')
  })
})
