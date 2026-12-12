import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { describe, expect, it } from 'vitest'
import { workspaceSelectionStorageKey, WORKSPACE_SELECTION_CONFLICT_TARGET } from '../../../src/lib/workspaceSelectionScope'

const root = process.cwd()
const hook = readFileSync(join(root, 'src/lib/useWorkspaceSelection.ts'), 'utf8')
const onboarding = readFileSync(join(root, 'src/pages/Onboarding.tsx'), 'utf8')
const migration = readFileSync(join(root, 'supabase/migrations/20261205193000_workspace_scoped_personalization.sql'), 'utf8')

describe('workspace-scoped personal tool selection', () => {
  it('isolates local preference caches by both user and business', () => {
    expect(workspaceSelectionStorageKey('user-a', 'business-a')).toBe(
      workspaceSelectionStorageKey('user-a', 'business-a'),
    )
    expect(workspaceSelectionStorageKey('user-a', 'business-a')).not.toBe(
      workspaceSelectionStorageKey('user-a', 'business-b'),
    )
    expect(workspaceSelectionStorageKey('user-a', 'business-a')).not.toBe(
      workspaceSelectionStorageKey('user-b', 'business-a'),
    )
  })

  it('reads and writes the selection using the same composite membership scope', () => {
    expect(WORKSPACE_SELECTION_CONFLICT_TARGET).toBe('user_id,business_id')
    expect(hook).toContain(".eq('user_id', userId)")
    expect(hook).toContain(".eq('business_id', businessId)")
    expect(hook).toContain('onConflict: WORKSPACE_SELECTION_CONFLICT_TARGET')
    expect(hook).toContain('workspaceSelectionStorageKey(userId, businessId)')
  })

  it('does not expose a previous workspace selection while the new scope loads', () => {
    expect(hook).toContain('const scopeReady = loadedScope === scopeKey')
    expect(hook).toContain('loading: loading || !scopeReady')
  })

  it('uses the composite key during first-workspace onboarding', () => {
    expect(onboarding).toContain('WORKSPACE_SELECTION_CONFLICT_TARGET')
    expect(onboarding).not.toContain("onConflict: 'user_id'")
  })

  it('replaces the user-only uniqueness rule and enforces current membership in RLS', () => {
    expect(migration).toContain('DROP CONSTRAINT IF EXISTS user_workspace_selections_user_key')
    expect(migration).toContain('UNIQUE (user_id, business_id)')
    expect(migration).toContain('public.get_current_staff()')
    expect(migration).toContain('current_staff.business_id = user_workspace_selections.business_id')
  })
})
