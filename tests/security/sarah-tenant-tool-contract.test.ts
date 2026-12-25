import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const edgeFiles = [
  'supabase/functions/sarah-plan/index.ts',
  'supabase/functions/sarah-approval/index.ts',
  'supabase/functions/sarah-execute/index.ts',
  'supabase/functions/sarah-adjudicate/index.ts',
  'supabase/functions/sarah-delegate/index.ts',
  'supabase/functions/sarah-specialist-run/index.ts',
]

describe('Sarah tenant and tool execution contracts', () => {
  it('requires an explicit business scope and rejects wildcard CORS in every Sarah Edge Function', () => {
    for (const path of edgeFiles) {
      const source = readFileSync(path, 'utf8')
      expect(source, path).toContain('business_id')
      expect(source, path).not.toMatch(/Access-Control-Allow-Origin['"]?\s*:\s*['"]\*['"]/)
      expect(source, path).not.toMatch(/\.limit\(1\)\.maybeSingle\(\)/)
    }
  })


  it('parses standard Bearer headers consistently in every Sarah Edge Function', () => {
    for (const path of edgeFiles) {
      const source = readFileSync(path, 'utf8')
      if (path.endsWith('/sarah-plan/index.ts')) {
        expect(source).toContain(".replace(/^Bearer\\s+/i, '')")
      } else {
        expect(source).toContain(".replace(/^Bearer\\s+/i, '')")
      }
      expect(source).not.toContain(".replace(/^Bearer\\\\s+/i, '')")
    }
  })

  it('derives action authorization and approval policy on the server, not from browser intent', () => {
    const approval = readFileSync('supabase/functions/sarah-approval/index.ts', 'utf8')
    const execution = readFileSync('supabase/functions/sarah-execute/index.ts', 'utf8')
    expect(approval).toContain('deriveSarahActionPolicy')
    expect(approval).toContain('resolveSarahSkill')
    expect(approval).not.toContain('body?.intent')
    expect(execution).toContain('deriveSarahActionPolicy')
    expect(execution).toContain('resolveSarahSkill')
    expect(execution).toContain('run.risk !== policy.risk')
    expect(execution).toContain('run.approval_required !== approvalRequired')
  })

  it('keeps action lifecycle RPCs behind service role and verifies same-business recipients', () => {
    const migration = readFileSync('supabase/migrations/20261225190000_sarah_action_service_role_lifecycle.sql', 'utf8')
    const actions = readFileSync('supabase/functions/_shared/sarah-execution.ts', 'utf8')
    expect(migration).toContain('GRANT EXECUTE ON FUNCTION public.create_sarah_action_run')
    expect(migration).toContain('TO service_role')
    expect(migration).toContain('REVOKE ALL ON FUNCTION public.complete_sarah_action')
    expect(actions).toContain(".eq('id', action.assigned_to).eq('business_id', businessId)")
    expect(actions).toContain(".eq('user_id', action.user_id).eq('business_id', businessId)")
    expect(actions).toContain('allowedTools.includes(action.type)')
  })
})
