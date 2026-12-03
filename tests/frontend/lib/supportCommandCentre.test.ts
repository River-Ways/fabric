import { describe, expect, it } from 'vitest'
import fs from 'node:fs'
import path from 'node:path'
import {
  canTransition,
  caseMatchesQuery,
  deriveSlaState,
  formatMinutes,
  groupCasesByStatus,
  isConsequentialSuggestion,
  slaTone,
  sortBySlaRisk,
  stageProgress,
  type SupportCase,
  type SupportStatus,
} from '../../../src/lib/support'

function makeCase(overrides: Partial<SupportCase> = {}): SupportCase {
  return {
    id: 'case-1',
    ticket_number: 'SUP-20261202-0001',
    subject: 'Cannot export invoice',
    status: 'open',
    priority: 'medium',
    source: 'email',
    category: 'billing',
    customer_name: 'Ada Customer',
    customer_email: 'ada@example.com',
    contact_id: 'contact-1',
    assignee_id: null,
    created_at: '2026-12-02T09:00:00.000Z',
    updated_at: '2026-12-02T09:00:00.000Z',
    first_response_at: null,
    first_response_due_at: '2026-12-02T13:00:00.000Z',
    resolution_due_at: '2026-12-03T09:00:00.000Z',
    resolved_at: null,
    closed_at: null,
    journey_stage_key: 'triage',
    escalated_at: null,
    satisfaction_rating: null,
    sla_state: 'on_track',
    first_response_state: 'on_track',
    reply_count: 0,
    steps_completed: 0,
    steps_total: 4,
    ...overrides,
  }
}

describe('support SLA display contract', () => {
  it('returns pending when no resolution clock exists', () => {
    expect(deriveSlaState(null, null, null)).toBe('pending')
  })

  it('returns met when resolved before the due time', () => {
    expect(deriveSlaState('2026-12-02T09:00:00Z', '2026-12-02T12:00:00Z', '2026-12-03T09:00:00Z'))
      .toBe('met')
  })

  it('returns breached when resolved after the due time', () => {
    expect(deriveSlaState('2026-12-02T09:00:00Z', '2026-12-04T09:00:00Z', '2026-12-03T09:00:00Z'))
      .toBe('breached')
  })

  it('returns breached while open past the due time', () => {
    expect(deriveSlaState('2026-12-02T09:00:00Z', null, '2026-12-03T09:00:00Z', new Date('2026-12-04T09:00:00Z')))
      .toBe('breached')
  })

  it('returns at_risk inside the final quarter of the window', () => {
    // 24h window: 09:00 -> next day 09:00. 04:00 leaves 5h, inside the last 25%.
    expect(deriveSlaState('2026-12-02T09:00:00Z', null, '2026-12-03T09:00:00Z', new Date('2026-12-03T04:00:00Z')))
      .toBe('at_risk')
  })

  it('returns on_track early in the window', () => {
    expect(deriveSlaState('2026-12-02T09:00:00Z', null, '2026-12-03T09:00:00Z', new Date('2026-12-02T12:00:00Z')))
      .toBe('on_track')
  })

  it('maps every SLA state to a distinct tone', () => {
    expect(slaTone('met')).toBe('success')
    expect(slaTone('on_track')).toBe('primary')
    expect(slaTone('at_risk')).toBe('warning')
    expect(slaTone('breached')).toBe('danger')
    expect(slaTone('pending')).toBe('muted')
  })

  it('formats minutes without inventing a value', () => {
    expect(formatMinutes(null)).toBe('—')
    expect(formatMinutes(undefined)).toBe('—')
    expect(formatMinutes(45)).toBe('45m')
    expect(formatMinutes(90)).toBe('1h 30m')
    expect(formatMinutes(120)).toBe('2h')
    expect(formatMinutes(1500)).toBe('1d 1h')
  })
})

describe('support transition contract (mirrors the server rule)', () => {
  it('blocks a staff member from closing an unresolved case', () => {
    expect(canTransition('active', 'closed', 'staff')).toEqual({
      allowed: false,
      reason: 'Closing an unresolved case needs an owner, admin or manager.',
    })
  })

  it('allows a manager to close an unresolved case', () => {
    expect(canTransition('active', 'closed', 'manager').allowed).toBe(true)
  })

  it('allows anyone to close an already-resolved case', () => {
    expect(canTransition('resolved', 'closed', 'staff').allowed).toBe(true)
  })

  it('denies an unknown destination status', () => {
    expect(canTransition('open', null, 'owner').allowed).toBe(false)
  })

  it('treats escalation and priority changes as consequential suggestions', () => {
    expect(isConsequentialSuggestion('escalate')).toBe(true)
    expect(isConsequentialSuggestion('set_priority')).toBe(true)
    expect(isConsequentialSuggestion('draft_reply')).toBe(false)
    expect(isConsequentialSuggestion(undefined)).toBe(false)
  })
})

describe('support board composition', () => {
  it('matches a query against the real case fields only', () => {
    const item = makeCase()
    expect(caseMatchesQuery(item, 'SUP-2026')).toBe(true)
    expect(caseMatchesQuery(item, 'ada')).toBe(true)
    expect(caseMatchesQuery(item, 'billing')).toBe(false)
    expect(caseMatchesQuery(item, '')).toBe(true)
  })

  it('groups cases by the configured status order', () => {
    const statuses: SupportStatus[] = [
      { key: 'open', label: 'Open', category: 'open', sort_order: 0, is_terminal: false },
      { key: 'closed', label: 'Closed', category: 'closed', sort_order: 1, is_terminal: true },
    ]
    const grouped = groupCasesByStatus(
      [makeCase({ id: 'a', status: 'open' }), makeCase({ id: 'b', status: 'closed' })],
      statuses,
    )
    expect(grouped.map((column) => column.status.key)).toEqual(['open', 'closed'])
    expect(grouped[0].cases).toHaveLength(1)
    expect(grouped[1].cases[0].id).toBe('b')
  })

  it('orders the riskiest SLA first', () => {
    const sorted = sortBySlaRisk([
      makeCase({ id: 'met', sla_state: 'met' }),
      makeCase({ id: 'breached', sla_state: 'breached' }),
      makeCase({ id: 'at-risk', sla_state: 'at_risk' }),
    ])
    expect(sorted.map((item) => item.id)).toEqual(['breached', 'at-risk', 'met'])
  })

  it('computes journey progress without inventing steps', () => {
    expect(stageProgress([])).toEqual({ completed: 0, total: 0, pct: 0 })
    expect(stageProgress([{ status: 'completed' }, { status: 'active' }, { status: 'pending' }]))
      .toEqual({ completed: 1, total: 3, pct: 33 })
  })
})

describe('support module contract', () => {
  const source = fs.readFileSync(path.resolve(process.cwd(), 'src/lib/support.ts'), 'utf8')
  const page = fs.readFileSync(path.resolve(process.cwd(), 'src/pages/Tickets.tsx'), 'utf8')
  const replyMigration = fs.readFileSync(
    path.resolve(process.cwd(), 'supabase/migrations/20261203180000_support_reply_author_binding.sql'),
    'utf8',
  )
  const aiPanel = fs.readFileSync(
    path.resolve(process.cwd(), 'src/components/support/SupportAiPanel.tsx'),
    'utf8',
  )

  it('routes every support mutation through a canonical RPC', () => {
    const rpcs = [
      'support_case_board', 'support_case_detail', 'support_case_create',
      'support_case_update', 'support_case_transition', 'support_case_assign',
      'support_case_escalate', 'support_case_advance_stage', 'support_case_link',
      'support_case_create_task', 'support_case_config', 'support_upsert_status',
      'support_delete_status', 'support_upsert_priority', 'support_upsert_sla_policy',
      'support_upsert_journey_stage', 'support_insights', 'support_ai_suggest',
      'support_apply_suggestion', 'support_dismiss_suggestion', 'support_case_reply',
    ]
    for (const rpc of rpcs) {
      expect(source, `missing RPC wrapper: ${rpc}`).toContain(rpc)
    }
  })

  it('routes replies through an identity-bound server RPC', () => {
    expect(source).toContain("supabase.rpc('support_case_reply'")
    expect(source).not.toMatch(/from\(['"]ticket_replies['"]\)\s*\.insert/)
    expect(page).not.toContain('sender_id:')
    expect(page).not.toContain('sender_name:')
    expect(replyMigration).toContain('public.get_current_staff()')
    expect(replyMigration).toContain('REVOKE INSERT ON TABLE public.ticket_replies')
    expect(replyMigration).toContain('GRANT EXECUTE ON FUNCTION public.support_case_reply')
  })

  it('never inserts a case directly into the tickets table', () => {
    expect(page).not.toMatch(/from\(['"]tickets['"]\)\s*\.insert/)
    expect(source).toContain('support_case_create')
  })

  it('presents AI output as proposals that require a human action', () => {
    expect(aiPanel).toContain('Suggestions only')
    expect(aiPanel).toContain('Apply')
    expect(aiPanel).toContain('Dismiss')
    expect(aiPanel).not.toMatch(/useEffect\([^)]*applySupportSuggestion/)
  })

  it('does not introduce a second support-only appearance system', () => {
    const shell = fs.readFileSync(path.resolve(process.cwd(), 'src/components/Shell.tsx'), 'utf8')
    const supportPage = fs.readFileSync(path.resolve(process.cwd(), 'src/pages/Tickets.tsx'), 'utf8')
    const appearanceCss = fs.readFileSync(path.resolve(process.cwd(), 'src/styles/app-brand-overrides.css'), 'utf8')
    const workspaceSettings = fs.readFileSync(path.resolve(process.cwd(), 'src/pages/BrandingSettings.tsx'), 'utf8')
    expect(shell).not.toContain("from '../lib/appearance'")
    expect(shell).not.toContain('useAppearance(')
    expect(supportPage).not.toContain('SupportAppearanceMenu')
    expect(appearanceCss).toContain('data-av-density="compact"')
    expect(appearanceCss).not.toContain('data-av-accent')
    expect(workspaceSettings).toContain('useBranding')
    expect(workspaceSettings).toContain('updateBranding')
  })
})
