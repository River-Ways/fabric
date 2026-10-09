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

  it('mfa: a backup code that fails to persist is not reported as consumed', () => {
    const src = read('src/lib/mfa.ts')
    const at = src.indexOf('export async function consumeBackupCode')
    const fn = src.slice(at, at + 700)
    // A backup code must be single-use: a discarded error would let the caller
    // proceed while the code stayed valid for reuse.
    expect(fn).toMatch(/const \{ error \} = await supabase/)
    expect(fn).toMatch(/if \(error\) throw error/)
  })

  it('approvalWorkflow: a failed decision row is not left as an unexplained approval', () => {
    const src = read('src/lib/approvalWorkflow.ts')
    // The request row is marked approved/rejected BEFORE the decision row is
    // written, so a discarded insert leaves the ledger disagreeing with itself.
    const inserts = src.match(/const \{ error: decisionError \} = await supabase\.from\('approval_decisions'\)\.insert/g) ?? []
    expect(inserts.length).toBe(3)
    expect(src.match(/if \(decisionError\) throw decisionError/g)?.length).toBe(3)
  })

  it('approvalWorkflow: the post-approval entity flip propagates its error', () => {
    const src = read('src/lib/approvalWorkflow.ts')
    // Each of the 7 entity updates must be checked; a silent failure leaves the
    // approval saying approved while the expense/PO/invoice stays pending.
    for (const table of ['expense_claims', 'leave_requests', 'purchase_orders', 'invoices']) {
      expect(src, `${table} must be checked`).toMatch(
        new RegExp(`from\\('${table}'\\)[\\s\\S]{0,120}if \\(error\\) throw error`),
      )
    }
  })

  it('crm: a lead that fails to mark converted does not report success', () => {
    const src = read('src/lib/crm.ts')
    expect(src).toMatch(/const \{ error: leadError \} = await supabase[\s\S]{0,160}from\('leads'\)/)
    expect(src).toMatch(/if \(leadError\)[\s\S]{0,200}success: false/)
  })

  it('ResourceBooking / CurrencyExchange / WorkflowBuilder: cancel, delete and cancel are not fire-and-forget', () => {
    for (const [file, needle] of [
      ['src/pages/ResourceBooking.tsx', "from('resource_bookings').update({ status: 'cancelled' })"],
      ['src/pages/CurrencyExchange.tsx', "from('exchange_rates').delete()"],
      ['src/pages/WorkflowBuilder.tsx', "from('workflows').delete()"],
    ] as const) {
      const src = read(file)
      expect(src).toContain(needle)
      // The binding precedes the call in the source, so look back from it.
      const at = src.indexOf(needle)
      const before = src.slice(Math.max(0, at - 200), at)
      expect(before, `${file} must bind the result`).toMatch(/const \{ error[^}]*\} = await supabase/)
      expect(src.slice(at, at + 400), `${file} must report the failure`).toMatch(/if \(error\)/)
    }
  })

  it('storage: a swallowing .catch() cannot observe a StorageError', () => {
    // storage-js RESOLVES with { data, error } for any StorageError (it rethrows
    // only a non-StorageError), so `.catch(() => undefined)` hides exactly the
    // failures that occur — a denied bucket policy or a missing object.
    for (const file of [
      'src/pages/DocumentsHub.tsx',
      'src/pages/ElectronicSignatures.tsx',
      'src/pages/CommentsAndTimeline.tsx',
      'src/lib/captureAttachments.ts',
    ]) {
      const src = read(file)
      expect(src, `${file} must not swallow a storage failure`).not.toMatch(
        /storage\s*\n?\s*\.from\([^)]*\)\s*\n?\s*\.\s*(remove|upload|move|copy)\([^)]*\)\s*\n?\s*\.catch\(\s*\(\s*\)\s*=>/,
      )
    }
  })

  it('storage rollback paths report an orphaned object instead of discarding it', () => {
    for (const file of [
      'src/pages/DocumentsHub.tsx',
      'src/pages/ElectronicSignatures.tsx',
    ]) {
      const src = read(file)
      expect(src, `${file} must bind the storage result`).toMatch(
        /const \{ error: storageError \} = await supabase\.storage/,
      )
      expect(src, `${file} must report it`).toMatch(
        /if \(storageError\) console\.error\('Rollback failed/,
      )
    }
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

// §23 — a failure must tell the user what happened and what they can do next.
// The gate (scripts/check_silent_catch.mjs) enforces this across src/pages;
// these lock the contract for the handlers fixed alongside it, so a regression
// is caught by the unit suite as well as the gate.
describe('an action handler does not fail silently', () => {
  const ACTIONS: Array<[string, RegExp]> = [
    ['Announcements', /That announcement could not be dismissed/],
    ['Announcements', /could not be marked as read/],
    ['AssetManagement', /That asset could not be saved/],
    ['CommentsAndTimeline', /That reaction could not be saved/],
    ['CurrencyExchange', /That exchange rate could not be saved/],
    ['DocumentsHub', /That folder could not be created/],
    ['ExpenseClaims', /That claim could not be submitted/],
    ['LeaseManagement', /That lease could not be created/],
    ['LeaseManagement', /could not be marked as paid/],
    ['LeaveManagement', /That leave request could not be submitted/],
    ['LiveChat', /could not be marked as read/],
    ['MaintenanceRequests', /That request could not be created/],
    ['MaintenanceRequests', /That status could not be saved/],
    ['WorkflowBuilder', /That workflow could not be saved/],
    ['WorkflowBuilder', /That workflow could not be updated/],
  ]

  it.each(ACTIONS)('%s reports the failure to the user', (page, message) => {
    expect(read(`src/pages/${page}.tsx`)).toMatch(message)
  })

  it('SearchPage: shows an error state instead of an empty result set', () => {
    const src = read('src/pages/SearchPage.tsx')
    expect(src).toMatch(/const \[searchError, setSearchError\]/)
    expect(src).toMatch(/setSearchError\('Search is unavailable right now/)
    // The error state must render ahead of the "no results" branch, or a failed
    // search still looks like a search that found nothing.
    expect(src.indexOf('searchError ?')).toBeLessThan(src.indexOf('results.length > 0 ? ('))
  })

  it('LeadCapture: never promises a callback for a lead it did not record', () => {
    const src = read('src/pages/LeadCapture.tsx')
    // The old code set submitted=true on BOTH the error branch and the catch,
    // so a lost lead still showed "a sales representative will contact you
    // within 24 hours" — a promise no one knew to keep.
    expect(src).not.toMatch(/Don't show error to user/)
    expect(src).not.toMatch(/Still show success/)
    const handler = src.slice(src.indexOf('const handleSubmit'), src.indexOf('if (submitted)'))
    // The success flag is set exactly once, after the write is known to land.
    expect(handler.match(/setSubmitted\(true\)/g)).toHaveLength(1)
    expect(handler.indexOf('setSubmitted(true)')).toBeGreaterThan(handler.indexOf('if (dbError)'))
    expect(handler).toMatch(/setError\('We could not send your details/)
    // And the message is rendered, not merely stored.
    expect(src).toMatch(/\{error && \(/)
  })

  it('DocumentsHub: reports the inspected-error branch, not just the catch', () => {
    const src = read('src/pages/DocumentsHub.tsx')
    // Both branches of the same operation must report; only the catch did.
    expect(src).toMatch(/console\.error\('Error creating folder:', error\)\n\s+alert\('That folder could not be created/)
    expect(src).toMatch(/console\.error\('Error updating document:', error\)\n\s+showToast\('That star could not be saved/)
  })
})
