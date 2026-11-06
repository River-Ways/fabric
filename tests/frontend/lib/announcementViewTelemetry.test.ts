import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

// Regression guard for an unactionable error raised by an ordinary read.
//
// `record_announcement_view` is absent in production, so the RPC returns
// PGRST202. The handler treated that as a user-facing failure: it threw, showed
// a blocking `alert("That could not be marked as read")`, and left the unread
// ring in place — so merely reading an announcement raised an error the user
// could not resolve, and every subsequent click repeated it.
//
// A view counter is telemetry. The contract: it never interrupts the user, and
// the local read state advances so the ring clears regardless.
const ROOT = join(__dirname, '..', '..', '..')
const read = (rel: string) => readFileSync(join(ROOT, rel), 'utf8')

describe('announcement view-counting never blocks the reader', () => {
  const src = read('src/pages/Announcements.tsx')

  function handler(): string {
    const start = src.indexOf('async function handleMarkViewed')
    expect(start, 'handleMarkViewed must exist').toBeGreaterThan(-1)
    return src.slice(start, src.indexOf('\n  }', src.indexOf('if (error)', start)))
  }

  it('does not alert the user when the view cannot be recorded', () => {
    const fn = handler()
    expect(fn).not.toMatch(/alert\(/)
    expect(fn).not.toMatch(/throw error/)
  })

  it('inspects the RPC error instead of discarding it', () => {
    const fn = handler()
    expect(fn).toMatch(/const \{ error \} = await supabase\.rpc\('record_announcement_view'/)
    expect(fn).toMatch(/if \(error\)/)
    // Reported, not silent.
    expect(fn).toMatch(/console\.warn/)
  })

  it('advances local read state so the unread ring clears', () => {
    const fn = handler()
    expect(fn).toMatch(/setUserAnnouncements\(prev => prev\.map/)
    expect(fn).toMatch(/is_viewed: true/)
  })

  it('no longer reloads the whole list on a view (which re-raised on failure)', () => {
    const fn = handler()
    expect(fn).not.toMatch(/loadData\(\)/)
  })
})
