import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

// Stage 2 contract: the delegated surface must derive everything from the
// server's answer. These are shape assertions on the real source, because the
// property being protected is architectural — "the interface is never the
// boundary". If someone later hardcodes a panel list, reads authority from the
// owner boolean, or calls supabase.rpc directly from the page, this fails.

const read = (p: string) => readFileSync(resolve(process.cwd(), p), 'utf8')

const workspace = read('src/pages/PlatformWorkspace.tsx')
const workforcePanel = read('src/components/platform/WorkforcePanel.tsx')
const wrappers = read('src/lib/platformWorkforce.ts')

describe('delegated workspace derives its surface from the server', () => {
  it('builds its tabs from the panels the server returned', () => {
    expect(workspace).toMatch(/\.\.\.workspace\.panels\.map\(/)
  })

  it('fetches a panel only when the server listed it', () => {
    for (const key of ['operations', 'security', 'analytics', 'support', 'payments']) {
      expect(workspace).toContain(`keys.includes('${key}')`)
    }
  })

  it('never consults the owner boolean', () => {
    expect(workspace).not.toContain('isRiverwaysAdmin')
    expect(workspace).not.toContain('is_riverways_admin')
  })

  it('states an explicit refusal instead of rendering an empty panel', () => {
    expect(workspace).toContain('<Refused')
  })

  it('revalidates when the tab becomes visible again', () => {
    expect(workspace).toContain('visibilitychange')
  })
})

describe('authority calls never originate in the interface', () => {
  it('the workspace page calls no RPC directly', () => {
    expect(workspace).not.toContain('supabase.rpc')
  })

  it('the workforce panel calls no RPC directly', () => {
    expect(workforcePanel).not.toContain('supabase.rpc')
  })

  it('every read wrapper treats a non-authorized payload as no data', () => {
    // Six reads guard inline; the four delegated panels share one helper, which
    // must guard too or all four silently become "authorized".
    const inlineGuards = wrappers.match(/authorized !== true/g) ?? []
    expect(inlineGuards.length).toBeGreaterThanOrEqual(6)
    expect(wrappers).toMatch(/async function panel<T>[\s\S]{0,300}authorized !== true/)
  })

  it('mutations surface the server refusal rather than assuming success', () => {
    const throwers = wrappers.match(/if \(error\) throw new Error/g) ?? []
    expect(throwers.length).toBeGreaterThanOrEqual(10)
  })
})

describe('workforce panel is a view over server decisions', () => {
  it('shows scope chips from the payload, not from a client-side guess', () => {
    expect(workforcePanel).toContain('e.live_scopes.map')
  })

  it('requires a business reason on every grant', () => {
    expect(workforcePanel).toMatch(/Business reason \(required\)/)
    expect(workforcePanel).toContain('grantReason')
  })

  it('surfaces employees whose work email has no sign-in account', () => {
    expect(workforcePanel).toContain('has_identity')
    expect(workforcePanel).toContain('no account yet')
  })

  it('does not offer owner-only scopes in the grant picker', () => {
    expect(workforcePanel).toContain('disabled={s.owner_only}')
  })
})
