import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

// Regression guard for a family of defects with one root cause.
//
// A supabase-js table builder RESOLVES with { data, error } — it does not throw
// on a database error. Code that awaited one and either (a) discarded the result
// or (b) wrapped it in try/catch therefore reported success while the write never
// landed. Each case below caused a user-visible falsehood, not just a log line.
const ROOT = join(__dirname, '..', '..', '..')
const read = (rel: string) => readFileSync(join(ROOT, rel), 'utf8')

describe('no mutation reports success it did not verify', () => {
  it('People: does not strip a member\'s roles when the replacement insert fails', () => {
    const src = read('src/pages/People.tsx')
    const block = src.slice(src.indexOf('const saveRoles'))
    const fn = block.slice(0, block.indexOf('\n  }\n'))
    // The read that captures what to restore.
    expect(fn).toMatch(/previousRoleIds/)
    // The delete and the insert are both inspected.
    expect(fn).toMatch(/error:\s*deleteError/)
    expect(fn).toMatch(/error:\s*insertError/)
    // The destructive delete is only reached after a successful read.
    expect(fn.indexOf('deleteError')).toBeGreaterThan(fn.indexOf('previousRoleIds'))
    // A failed restore is reported as its own outcome, not a generic failure.
    expect(fn).toMatch(/could not be restored/)
  })

  it('NotificationBell: reverts the optimistic read-flip when the write fails', () => {
    const src = read('src/components/NotificationBell.tsx')
    // The old dead try/catch is gone.
    expect(src).not.toMatch(/catch \(err\) \{\s*console\.error\('Failed to mark notification as read/)
    const fn = src.slice(src.indexOf('const markAsRead'), src.indexOf('const markAllAsRead'))
    expect(fn).toMatch(/const \{ error \} = await supabase/)
    expect(fn).toMatch(/if \(error\)/)
    // It must undo the optimistic update, not merely log.
    expect(fn).toMatch(/is_read: false/)
  })

  it('Notifications: marks read on the server before flipping local state', () => {
    const src = read('src/components/Notifications.tsx')
    const fn = src.slice(src.indexOf('async function markAsRead'), src.indexOf('async function markAllAsRead'))
    expect(fn).toMatch(/const \{ error \} = await supabase/)
    // The early return must come BEFORE the optimistic set.
    expect(fn.indexOf('if (error)')).toBeLessThan(fn.indexOf('setNotifications'))
  })

  it('PersonaHub: keeps the editor open and says so when a save fails', () => {
    const src = read('src/pages/PersonaHub.tsx')
    expect(src).toMatch(/setSaveError/)
    const save = src.slice(src.indexOf('async function save()'))
    const fn = save.slice(0, save.indexOf('\n  }\n'))
    expect(fn).toMatch(/const \{ error \} = await supabase/)
    // setEditing(null) closes the editor — it must not run on failure.
    expect(fn.indexOf('if (error)')).toBeLessThan(fn.indexOf('setEditing(null)'))
  })

  it('BusinessInfrastructure: does not close a form whose write failed', () => {
    const src = read('src/pages/BusinessInfrastructure.tsx')
    for (const table of ['recurring_expenses', 'time_entries']) {
      const at = src.indexOf(`from('${table}').insert`)
      expect(at, `${table} insert must exist`).toBeGreaterThan(-1)
      // The destructure sits on the same line, just before `from(`.
      const fn = src.slice(Math.max(0, at - 60), at + 400)
      expect(fn).toMatch(/const \{ error \} = await supabase/)
      expect(fn.indexOf('if (error)')).toBeLessThan(fn.indexOf('setShowForm(false)'))
    }
  })

  it('ControlAuditHub: does not clear the incident input on a failed insert', () => {
    const src = read('src/pages/ControlAuditHub.tsx')
    const at = src.indexOf("from('incidents').insert")
    const fn = src.slice(at, at + 400)
    expect(fn).toMatch(/const \{ error \} = await supabase/)
    expect(fn.indexOf('if (error)')).toBeLessThan(fn.indexOf("setNewTitle('')"))
    // advance_incident is an RPC, which can also fail without throwing.
    expect(src).toMatch(/const \{ error \} = await supabase\.rpc\('advance_incident'/)
  })

  it('NotificationsCenter: reports a failed mark/delete instead of reloading as if it worked', () => {
    const src = read('src/pages/NotificationsCenter.tsx')
    for (const fn of ['async function markAsRead', 'async function markAllAsRead', 'async function deleteNotification']) {
      const at = src.indexOf(fn)
      expect(at, `${fn} must exist`).toBeGreaterThan(-1)
      const body = src.slice(at, at + 600)
      expect(body).toMatch(/const \{ error \} = await supabase/)
      // The reload must not run unconditionally after a failure.
      expect(body.indexOf('if (error)')).toBeLessThan(body.indexOf('loadNotifications()'))
      expect(body).toMatch(/setActionError/)
    }
    // The user must actually see it.
    expect(src).toMatch(/role="alert"/)
  })

  it('Meetings: does not claim reminders were sent when none were', () => {
    const src = read('src/pages/Meetings.tsx')
    const at = src.indexOf('const remind=')
    const fn = src.slice(at, at + 900)
    expect(fn).toMatch(/const \{error\}=await supabase\.from\('notifications'\)\.insert/)
    // The blanket success claim is gone.
    expect(fn).not.toMatch(/showToast\('Reminders sent','success'\)\}/)
    expect(fn).toMatch(/Reminders could not be sent/)
  })
})
