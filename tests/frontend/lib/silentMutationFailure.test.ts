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

  it('Approvals page: failed queue reads are visible and retryable', () => {
    const src = read('src/pages/Approvals.tsx')
    expect(src).toMatch(/error: pendingError/)
    expect(src).toMatch(/error: historyError/)
    expect(src).toMatch(/if \(pendingError\) throw pendingError/)
    expect(src).toMatch(/if \(historyError\) throw historyError/)
    expect(src).toMatch(/setLoadError\('Approvals could not be loaded/)
    expect(src).toMatch(/role="alert"/)
    expect(src).toMatch(/onClick=\{loadApprovals\}/)
  })

  it('Approvals page: resolves membership before rendering a queue spinner', () => {
    const src = read('src/pages/Approvals.tsx')
    expect(src).toMatch(/loading: authLoading, staffChecked, membership/)
    expect(src).toMatch(/authLoading \|\| !staffChecked/)
    expect(src).toMatch(/membership !== 'member'/)
    expect(src).toMatch(/role="alert"/)
    expect(src).toMatch(/setLoading\(false\)/)
  })

  it('Approvals page: recent history is not permanently filtered out', () => {
    const src = read('src/pages/Approvals.tsx')
    expect(src).not.toMatch(/filterStatus/)
    const history = src.slice(src.indexOf('const filteredHistory'), src.indexOf('if (authLoading'))
    expect(history).toMatch(/history\.filter/)
    expect(history).toMatch(/filterType/)
  })

  it('Approvals page: approve and reject use one atomic server-side decision', () => {
    const src = read('src/pages/Approvals.tsx')
    expect(src.match(/rpc\('decide_approval'/g)).toHaveLength(2)
    expect(src).toMatch(/p_action: 'approve'/)
    expect(src).toMatch(/p_action: 'reject'/)
    expect(src).not.toMatch(/from\('approval_requests'\)\s*\.update/)
    expect(src).not.toMatch(/from\('approval_actions'\)\.insert/)
    const calls = src.match(/rpc\('decide_approval',[\s\S]*?\n\s*\}\)/g) ?? []
    expect(calls).toHaveLength(2)
    for (const call of calls) expect(call).not.toMatch(/p_approver_id/)
  })

  it('Approvals page: relies on the durable approval event for protocol startup', () => {
    const src = read('src/pages/Approvals.tsx')
    const approve = src.slice(src.indexOf('const handleApprove'), src.indexOf('const handleReject'))
    expect(approve).toMatch(/data: decisionData, error/)
    expect(approve).toMatch(/decision\?\.follow_up_error/)
    expect(approve).toMatch(/Approval was saved\. A follow-up action is delayed and queued for retry/)
    expect(approve).not.toMatch(/rpc\('start_approval_protocol'/)
    const reject = src.slice(src.indexOf('const handleReject'), src.indexOf('const getTypeIcon'))
    expect(reject).toMatch(/decision\?\.follow_up_error/)
    expect(reject).toMatch(/Rejection was saved\. A follow-up workflow is delayed and queued for retry/)
  })

  it('Approvals page: exposes rejection policy failures and prevents modal double submit', () => {
    const src = read('src/pages/Approvals.tsx')
    expect(src).toMatch(/msg\.includes\('Rejection blocked'\)/)
    const modal = src.slice(src.indexOf('{selectedRequest &&'))
    expect(modal).toMatch(/onClick=\{\(\) => handleReject\(selectedRequest\)\}[\s\S]{0,160}disabled=\{processing\}/)
    expect(modal).toMatch(/onClick=\{\(\) => handleApprove\(selectedRequest\)\}[\s\S]{0,160}disabled=\{processing\}/)
  })

  it('businessEvents: exposes the canonical approval decision event types', () => {
    const src = read('src/lib/platform/businessEvents.ts')
    expect(src).toMatch(/APPROVAL_STEP_APPROVED: 'approval_step_approved'/)
    expect(src).toMatch(/APPROVAL_APPROVED: 'approval_approved'/)
    expect(src).toMatch(/APPROVAL_REJECTED: 'approval_rejected'/)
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

  // The RPC family of the same defect. supabase.rpc() also resolves with
  // { data, error }, so `try { await supabase.rpc(...) } catch {}` cannot see a
  // rejected call — and a try/catch that toasts success on BOTH paths tells the
  // user the operation worked whichever way it went.
  it('MigrationPipeline: does not report a stage advance it never observed', () => {
    const src = read('src/pages/MigrationPipeline.tsx')
    const fn = src.slice(src.indexOf('async function advance'))
    const body = fn.slice(0, fn.indexOf('\n  }\n'))
    expect(body).not.toMatch(/try \{/)
    expect(body).toMatch(/const \{ error \} = await supabase\.rpc\('advance_migration'/)
    expect(body.indexOf("showToast('Could not advance', 'error')")).toBeLessThan(
      body.indexOf('showToast(`Advanced to ${nextStage}`, \'success\')'),
    )
  })

  it('Requisitions: a failed submit is not reported as submitted', () => {
    const src = read('src/pages/Requisitions.tsx')
    // The requisition row exists after create_requisition, so a failed
    // submit_requisition must say so — otherwise it sits as a draft while the
    // approver is told to expect it.
    expect(src).toMatch(/const \{ error: submitError \} = await supabase\.rpc\('submit_requisition'/)
    expect(src).toMatch(/created as a draft, but submitting it for approval failed/)
    const submit = src.indexOf("rpc('submit_requisition'")
    expect(src.indexOf('if (submitError)')).toBeGreaterThan(submit)
    expect(src.indexOf("showToast('Requisition submitted for approval!', 'success')")).toBeGreaterThan(
      src.indexOf('} else {', submit),
    )
  })

  it('MeetingCapture: does not report a recording as saved before it is registered', () => {
    const src = read('src/pages/MeetingCapture.tsx')
    // The blob is already in storage, but the media row comes from this RPC.
    // If it fails the file exists with no record pointing at it.
    expect(src).toMatch(/const \{error:finalizeError\}=await supabase\.rpc\('finalize_recording'/)
    expect(src.indexOf("showToast('Meeting recording saved','success')")).toBeGreaterThan(
      src.indexOf('if(finalizeError)'),
    )
  })

  it('DataQuality: a scan that could not run is not reported as complete', () => {
    const src = read('src/pages/DataQuality.tsx')
    expect(src).toMatch(/const result = await scanDataQuality\(bid\)/)
    expect(src).toMatch(/if \(!result\.ok\)/)
    expect(src.indexOf("showToast('Data-quality scan complete', 'success')")).toBeGreaterThan(
      src.indexOf('if (!result.ok)'),
    )
    // And the wrapper must inspect the error rather than swallow it in a catch
    // that a resolved { error } can never reach.
    const os = read('src/lib/businessOS.ts')
    const fn = os.slice(os.indexOf('export async function scanDataQuality'))
    const body = fn.slice(0, fn.indexOf('\n}'))
    expect(body).toMatch(/const \{ error \} = await supabase\.rpc\('scan_data_quality'/)
    expect(body).toMatch(/return \{ ok: false, error: error\.message \}/)
    expect(body).not.toMatch(/catch/)
  })

  it('ControlAuditHub: a reconciliation that could not run is not silently skipped', () => {
    const src = read('src/pages/ControlAuditHub.tsx')
    const fn = src.slice(src.indexOf('async function runCheck'))
    const body = fn.slice(0, fn.indexOf('\n  }\n'))
    expect(body).toMatch(/const \{ error \} = await supabase\.rpc\('run_reconciliation'/)
    expect(body).toMatch(/That reconciliation could not run/)
    // No try/finally, which would clear the spinner without ever inspecting.
    expect(body).not.toMatch(/try \{/)
  })

  it('Chat: a failed channel join does not look like a successful one', () => {
    const src = read('src/pages/Chat.tsx')
    const fn = src.slice(src.indexOf('const joinChannel'))
    const body = fn.slice(0, fn.indexOf('\n  }\n'))
    expect(body).toMatch(/const \{ error \} = await supabase\.rpc\('join_channel'/)
    expect(body).toMatch(/Could not join that channel/)
    // The failure must return before the reload/select, or the UI proceeds as
    // though the join succeeded.
    expect(body.indexOf('Could not join that channel')).toBeLessThan(body.indexOf('await loadChannels()'))
  })

  it('GovernanceHub: a failed read renders as a failure, not as empty', () => {
    const src = read('src/pages/GovernanceHub.tsx')
    // Six tab loaders discarded the read error and rendered "no data", which is
    // indistinguishable from a genuinely empty section — and only one of the two
    // is actionable.
    expect(src.match(/const \[loadError, setLoadError\] = useState<string \| null>\(null\)/g)).toHaveLength(6)
    expect(src).not.toMatch(/console\.warn\('\[GovernanceHub\] load failed'/)
    expect(src.match(/if \(loadError\) return <LoadFailure message=\{loadError\} \/>/g)).toHaveLength(6)
    expect(src).toMatch(/function LoadFailure\(/)
    // And the seed RPC failure propagates rather than yielding an empty tab.
    expect(src).toMatch(/if \(seedError\) throw seedError/)
  })

  it('NotificationBell: a failed mark-as-read is not an invisible click', () => {
    const src = read('src/components/Notifications.tsx')
    // The optimistic update is skipped on error, so without a message the click
    // appears to do nothing at all.
    expect(src).toMatch(/setActionError\('That notification could not be marked as read\.'\)/)
    expect(src).toMatch(/setActionError\('Your notifications could not be marked as read\.'\)/)
    expect(src.match(/setActionError\(null\)/g)?.length).toBeGreaterThanOrEqual(2)
    // Stored is not enough — it has to render, ahead of the list it describes.
    expect(src).toMatch(/\{actionError && \(/)
    expect(src.indexOf('{actionError && (')).toBeLessThan(src.indexOf('{loading ? ('))
  })

  it('gate exceptions are keyed by handler, not by line', () => {
    // A line-keyed exception silently un-excepts its site the moment anyone
    // edits above it — the gate then either reports a reviewed decision as a
    // fresh failure, or (worse) lets a real regression inherit the stale
    // exception. Both gates must key on something a refactor preserves.
    for (const gate of ['scripts/check_silent_catch.mjs', 'scripts/check_unchecked_mutations.mjs']) {
      const src = read(gate)
      const block = src.slice(src.indexOf('const EXCEPTIONS'), src.indexOf('\n}', src.indexOf('const EXCEPTIONS')))
      const keys = [...block.matchAll(/^\s*'([^']+)':/gm)].map((m) => m[1])
      expect(keys.length).toBeGreaterThan(0)
      for (const key of keys) {
        // `<path>:<handler>` — a trailing numeric segment means a line number.
        expect(key, `${gate} exception key looks line-keyed: ${key}`).not.toMatch(/:\d+$/)
      }
    }
  })
})
