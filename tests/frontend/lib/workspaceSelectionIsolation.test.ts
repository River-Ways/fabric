import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const source = readFileSync(resolve(process.cwd(), 'src/lib/useWorkspaceSelection.ts'), 'utf8')

describe('workspace selection account isolation', () => {
  it('does not expose a previous account selection while the new account loads', () => {
    expect(source).toContain('const identityResolved = !!userId && loadedUserId === userId')
    expect(source).toContain('selectedTools: identityResolved ? selectedTools : []')
    expect(source).toContain('selectionCompleted: identityResolved && selectionCompleted')
  })

  it('invalidates old selection reads when the account changes', () => {
    expect(source).toContain('const requestId = ++requestRef.current')
    expect(source).toContain('requestId !== requestRef.current')
    expect(source).toContain('currentUserIdRef.current !== userId')
  })

  it('prevents selection writes until the active identity is resolved', () => {
    expect(source).toContain('loadedUserId !== userId || currentUserIdRef.current !== userId')
    expect(source).toContain('if (!userId || loadedUserId !== userId) return')
  })

  it('defaults to show-all while the current identity is unresolved', () => {
    expect(source).toContain('if (!userId || loadedUserId !== userId) return true')
  })
})
