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

  it('BusinessInfrastructure and TimeTracking keep forms open when writes fail', () => {
    const infrastructure = read('src/pages/BusinessInfrastructure.tsx')
    const expenseAt = infrastructure.indexOf("from('recurring_expenses').insert")
    expect(expenseAt).toBeGreaterThan(-1)
    const expenseWrite = infrastructure.slice(Math.max(0, expenseAt - 60), expenseAt + 500)
    expect(expenseWrite).toContain('const { error } = await supabase')
    expect(expenseWrite.indexOf('if (error)')).toBeLessThan(expenseWrite.indexOf('setShowForm(false)'))

    const timeTracking = read('src/pages/TimeTracking.tsx')
    const manualAt = timeTracking.indexOf('async function handleAddManual')
    expect(manualAt).toBeGreaterThan(-1)
    const manualWrite = timeTracking.slice(manualAt, manualAt + 1500)
    expect(manualWrite).toContain("const { error } = await supabase.rpc('add_manual_time_entry'")
    expect(manualWrite.indexOf('if (error)')).toBeLessThan(manualWrite.indexOf("showToast('Time entry added!'"))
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

  it('approvalWorkflow surfaces failed atomic decisions and records them server-side', () => {
    const src = read('src/lib/approvalWorkflow.ts')
    for (const name of ['approveRequest', 'rejectRequest']) {
      const start = src.indexOf(`export async function ${name}`)
      expect(start).toBeGreaterThan(-1)
      const next = src.indexOf('export async function', start + 1)
      const fn = src.slice(start, next > -1 ? next : undefined)
      expect(fn).toContain("supabase.rpc('decide_approval_request'")
      expect(fn).toContain('if (error) throw error')
      if (name === 'approveRequest') {
        expect(fn).toContain('if (!result?.decision_status)')
      } else {
        expect(fn).toContain("if (result?.decision_status !== 'rejected')")
      }
    }

    const migration = read('supabase/migrations/20261111100000_atomic_approval_decisions.sql')
    expect(migration).toContain('INSERT INTO public.approval_actions')
    expect(migration).toContain('UPDATE public.approvals')
  })

  it('approvalWorkflow preserves the configured multi-level approval chain', () => {
    const src = read('src/lib/approvalWorkflow.ts')
    const start = src.indexOf('export async function createApprovalRequest')
    const end = src.indexOf('// Get pending approvals', start)
    const fn = src.slice(start, end)

    // Rule lookup errors must stop creation; silently falling back to one step
    // would turn a configured multi-approver control into a weaker workflow.
    expect(fn).toMatch(/const rule = await getApprovalRule\(businessId, type, amount\)/)
    expect(src).toMatch(/r\.min_amount == null \|\| amount >= r\.min_amount/) 
    expect(src).toMatch(/r\.max_amount == null \|\| amount < r\.max_amount/)
    expect(fn).toMatch(/const configuredApprovers = rule\?\.required_approvers \|\| \[\]/)
    expect(fn).toMatch(/Array\.isArray\(configuredApprovers\)/)
    expect(fn).toMatch(/matching approval rule has no configured approver steps/)
    expect(fn).toMatch(/Every approval step must identify an approver role or a specific user/)
    expect(fn).toMatch(/Number\.isInteger\(level\) && level > 0/)
    expect(fn).toMatch(/const orderedLevels = \[\.\.\.configuredLevels\]\.sort/)
    expect(fn).toMatch(/level !== index \+ 1/)
    expect(fn).toMatch(/Approval rule levels must be unique and sequential/)
    expect(fn).toMatch(/total_steps: totalSteps/)
    expect(fn).not.toMatch(/total_steps:\s*1\b/)
  })

  it('approvalWorkflow commits supported entity transitions inside the atomic decision RPC', () => {
    const client = read('src/lib/approvalWorkflow.ts')
    for (const table of ['expense_claims', 'leave_requests', 'purchase_orders', 'invoices']) {
      expect(client).not.toContain(`.from('${table}')`)
    }

    const migration = read('supabase/migrations/20261111100000_atomic_approval_decisions.sql')
    expect(migration).toContain('PERFORM public.decide_expense_claim(')
    expect(migration).toContain('PERFORM public.decide_leave_request(')
    expect(migration).toContain('PERFORM public.transition_purchase_order(')
    expect(migration).toContain('This approval type must be completed in its dedicated Finance workflow')
    expect(migration).toContain("IF v_approval.entity_type NOT IN ('timesheet', 'expense', 'leave', 'purchase_order', 'general')")

    const purchaseOrders = read('supabase/migrations/20261111140000_atomic_purchase_order_drafts.sql')
    expect(purchaseOrders).toContain("ELSIF p_new_status = 'cancelled'")
  })

  it('recurring expense failures stay visible in the form', () => {
    const src = read('src/pages/BusinessInfrastructure.tsx')
    expect(src).toContain("setSaveError('We could not save this recurring expense.")
    expect(src).toContain('role="alert"')
    expect(src).not.toContain("alert('Failed to save recurring expense")
  })

  it('unsupported approval types are not actionable in the generic queue', () => {
    const src = read('src/pages/Approvals.tsx')
    expect(src).toContain("if (!canDecideInQueue(request.type))")
    expect(src).toContain('No decision can be recorded from this queue.')
    expect(src).toContain("['expense', 'leave', 'purchase_order', 'timesheet', 'general'].includes(type)")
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
