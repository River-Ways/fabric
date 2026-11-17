import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

// Regression: two core-module workflows could not be completed by a real
// customer.
//
// 1. CRM. `mineOnly` defaults to true for sales roles (staff/team_lead) and the
//    filter matched `d.assignee_id === staff.id || d.owner_id === staff.id`.
//    `deals` has NO assignee_id column (verified against the migrated schema),
//    nothing populated owner_id, and CRM.tsx's addDeal never sent it. A
//    salesperson therefore created a deal and it immediately disappeared from
//    their own default view.
//
// 2. Finance. `bank_accounts.account_id` is NOT NULL and FK -> accounts(id),
//    and `bank_accounts.name` is NOT NULL. FinanceCenter's add-account form
//    collected neither, so every insert failed with
//    'null value in column "account_id"'.
//
// These assertions fail against the pre-fix code and pass after it.
const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..')
const crm = readFileSync(resolve(root, 'src/pages/CRM.tsx'), 'utf8')
const finance = readFileSync(resolve(root, 'src/pages/FinanceCenter.tsx'), 'utf8')
const migration = readFileSync(
  resolve(root, 'supabase/migrations/20261111090000_core_module_workflow_closure.sql'),
  'utf8',
)
const hrMigration = readFileSync(
  resolve(root, 'supabase/migrations/20261110120000_hr_workflow_defect_closure.sql'),
  'utf8',
)

describe('CRM deals record an owner so "My deals" is never empty', () => {
  it('addDeal sends owner_id resolved for the active business', () => {
    const insert = crm.slice(crm.indexOf("from('deals').insert("))
    const body = insert.slice(0, insert.indexOf('}).select()'))
    expect(body).toContain('owner_id: ownerStaffId')
  })

  it('the owner id is resolved against the active business, not the ambient staff row', () => {
    // After a subsidiary switch, `staff` belongs to another business; sending
    // its id would be dropped by bridge_deal_owner and the deal left unattributed.
    expect(crm).toContain('staff.business_id === bid')
    expect(crm).toContain(".eq('user_id', staff?.user_id")
  })

  it('the My-deals filter only matches a column that exists (owner_id)', () => {
    const filter = crm.slice(crm.indexOf('const filteredDeals'))
    const body = filter.slice(0, filter.indexOf('const filteredContacts'))
    expect(body).toContain('d.owner_id === ownerStaffId')
    // deals has no assignee_id column; matching it was dead code.
    expect(body).not.toContain('d.assignee_id')
  })

  it('the migration backfills owner_id server-side for every caller', () => {
    expect(migration).toContain('bridge_deal_owner')
    expect(migration).toContain('before insert or update of owner_id, business_id on public.deals')
    expect(migration).toContain('new.owner_id := v_staff_id')
  })

  it('the trigger rejects an owner from another business', () => {
    // deals.owner_id -> staff(id) is a global FK. The trigger must reject,
    // not silently discard, a cross-business owner assignment.
    const fn = migration.slice(migration.indexOf('function public.bridge_deal_owner'))
    const body = fn.slice(0, fn.indexOf('drop trigger if exists bridge_deal_owner_trg'))
    expect(body).toContain('s.business_id = new.business_id')
    expect(body).toContain("Deal owner must belong to the deal business.")
    expect(body).toContain("using errcode = '42501'")
  })
})

describe('Finance bank accounts satisfy their required columns', () => {
  it('FinanceCenter routes creation through the canonical RPC', () => {
    expect(finance).toContain("rpc('create_bank_account'")
    expect(finance).not.toContain("from('bank_accounts').insert(")
  })

  it('the RPC supplies account_id and name from a real chart-of-accounts row', () => {
    expect(migration).toContain('ensure_default_chart_of_accounts')
    expect(migration).toContain('insert into public.accounts')
    expect(migration).toContain('p_business_id, v_account_id, btrim(p_account_name), btrim(p_account_name)')
  })

  it('the RPC is membership-guarded (cross-tenant creation refused)', () => {
    const fn = migration.slice(migration.indexOf('function public.create_bank_account'))
    expect(fn).toContain("raise exception 'Not a member of this business' using errcode = '42501'")
  })

  it('the chart-of-accounts helper is membership-guarded too', () => {
    const fn = migration.slice(migration.indexOf('function public.ensure_default_chart_of_accounts'))
    const body = fn.slice(0, fn.indexOf('function public.create_bank_account'))
    expect(body).toContain('Not a member of this business')
  })
})

describe('Tasks can be attached to the project they belong to', () => {
  const tasks = readFileSync(resolve(root, 'src/pages/Tasks.tsx'), 'utf8')

  it('addTask sends project_id', () => {
    const payload = tasks.slice(tasks.indexOf('const payload = {'))
    const body = payload.slice(0, payload.indexOf('}'))
    expect(body).toContain('project_id: newProject || null')
  })

  it('the form offers a project selector sourced from the real projects table', () => {
    expect(tasks).toContain("from('projects')")
    expect(tasks).toContain('value={newProject}')
    expect(tasks).toContain('No project')
  })

  it('the attached project is shown back on the task row', () => {
    // Writing project_id with no way to observe it made the journey write-only.
    expect(tasks).toContain('projectName')
    expect(tasks).toContain('projects.find((p) => p.id === task.project_id)')
  })

  it('the migration keeps project_id inside the task business', () => {
    expect(migration).toContain('bridge_task_project')
    expect(migration).toContain('before insert or update of project_id, business_id on public.tasks')
    expect(migration).toContain('p.business_id = new.business_id')
  })
})

describe('the closure migration is safe to re-apply', () => {
  it('uses idempotent object creation', () => {
    expect(migration).toContain('create or replace function')
    expect(migration).toContain('drop trigger if exists bridge_deal_owner_trg')
    expect(migration).toContain('on conflict (business_id, code) do update')
  })

  it('never grants the privileged helpers to anon', () => {
    expect(migration).toContain('revoke all on function public.create_bank_account')
    expect(migration).toContain('revoke all on function public.ensure_default_chart_of_accounts')
    expect(migration).toContain('revoke all on function public.bridge_deal_owner')
    expect(migration).toContain('revoke all on function public.bridge_task_project')
  })

  it('declares the tenant guard inline so a re-apply cannot strip it', () => {
    // The zzzz tenant-rpc closure injects assert_business_access into these
    // bodies; re-applying this file used to overwrite and lose it.
    const fn = migration.slice(migration.indexOf('function public.create_bank_account'))
    expect(fn).toContain('perform public.assert_business_access(p_business_id)')
  })

  it('keeps service_role able to call the RPCs (cron/edge convention)', () => {
    expect(migration).toContain('to authenticated, service_role')
  })
})


describe('meeting and Sarah workflows survive common client-side edge cases', () => {
  const meetings = readFileSync(resolve(root, 'src/pages/Meetings.tsx'), 'utf8')
  const sarah = readFileSync(resolve(root, 'src/pages/AskAvenize.tsx'), 'utf8')

  it('meeting defaults use the browser local calendar date, not UTC', () => {
    expect(meetings).toContain("const today=()=>{const d=new Date();")
    expect(meetings).toContain("d.getFullYear()")
    expect(meetings).toContain("d.getMonth()+1")
    expect(meetings).not.toContain("const today=()=>new Date().toISOString().slice(0,10)")
  })

  it('legacy or malformed meeting agenda data cannot crash edit mode', () => {
    expect(meetings).toContain('const parseAgenda=(value?:string|null):AgendaItem[]=>')
    expect(meetings).toContain('catch{return []}')
    expect(meetings).toContain('setAgenda(parseAgenda(m.agenda))')
  })

  it('a stopped Sarah request cannot clear the controller for a newer request', () => {
    expect(sarah).toContain('inFlight.current?.abort()')
    expect(sarah).toContain('if (inFlight.current === controller) inFlight.current = null')
    expect(sarah).not.toContain('const stop = () => {\n    inFlight.current?.abort()\n    inFlight.current = null')
  })
})


describe('CRM owner resolution stays inside the selected workspace', () => {
  it('clears the previous workspace owner before resolving the next one', () => {
    expect(crm).toContain('setOwnerStaffId(null)')
    expect(crm).toContain('staff.business_id === bid')
  })

  it('prevents sales users creating an unattributed deal while owner resolution is pending', () => {
    const addDeal = crm.slice(crm.indexOf('const addDeal = async () =>'))
    const guard = addDeal.slice(0, addDeal.indexOf("if (!newDealForm.title"))
    expect(guard).toContain('isSalesIndividual && !ownerStaffId')
    expect(guard).toContain('Please try again.')
  })
})


describe('CRM monetary values retain precision', () => {
  it('accepts decimal values without integer truncation', () => {
    expect(crm).toContain("const dealValue = newDealForm.value.trim() === '' ? 0 : Number(newDealForm.value)")
    expect(crm).toContain('value: dealValue')
    expect(crm).not.toContain('parseInt(newDealForm.value)')
  })

  it('rejects non-finite and negative deal values before writing', () => {
    const addDeal = crm.slice(crm.indexOf('const addDeal = async () =>'))
    const validation = addDeal.slice(0, addDeal.indexOf('const stageInfo'))
    expect(validation).toContain('!Number.isFinite(dealValue) || dealValue < 0')
    expect(validation).toContain('return')
  })
})


describe('Sarah conversation history is isolated across account/workspace changes', () => {
  const sarah = readFileSync(resolve(root, 'src/pages/AskAvenize.tsx'), 'utf8')

  it('ignores a history response after its owning effect has been cleaned up', () => {
    expect(sarah).toContain('let cancelled = false')
    expect(sarah).toContain('if (cancelled) return')
    expect(sarah).toContain('return () => { cancelled = true }')
  })

  it('does not allow a new question to race the initial history restore', () => {
    const ask = sarah.slice(sarah.indexOf('const ask = async (question: string)'))
    expect(ask.slice(0, ask.indexOf('setInput'))).toContain('!historyLoaded')
    expect(sarah).toContain('disabled={!input.trim() || !historyLoaded}')
  })

  it('resets the conversation view before loading the next user history', () => {
    const effect = sarah.slice(sarah.indexOf('useEffect(() => {\n    let cancelled = false'))
    expect(effect.slice(0, effect.indexOf('supabase'))).toContain('setMessages([])')
    expect(effect).toContain(".eq('user_id', staff.user_id)")
  })
})


describe('CRM only reports deal mutations when the active-tenant row was affected', () => {
  it('checks the returned row for deal updates and scopes by business', () => {
    const update = crm.slice(crm.indexOf('const updateDeal = async'))
    const body = update.slice(0, update.indexOf('const deleteDeal'))
    expect(body).toContain(".eq('business_id', bid).select('id').maybeSingle()")
    expect(body).toContain('if (!data) throw new Error')
  })

  it('checks the returned row for deal deletes and scopes by business', () => {
    const remove = crm.slice(crm.indexOf('const deleteDeal = async'))
    const body = remove.slice(0, remove.indexOf('const addContact'))
    expect(body).toContain(".eq('business_id', bid).select('id').maybeSingle()")
    expect(body).toContain('if (!data) throw new Error')
  })
})


describe('CRM stage probabilities preserve the full 0–100 range', () => {
  it('does not replace the Lost stage zero probability with the default', () => {
    expect(crm).toContain('probability: stageInfo?.probability ?? 50')
    expect(crm).not.toContain('probability: stageInfo?.probability || 50')
  })

  it('updates probability when a deal changes stage', () => {
    const update = crm.slice(crm.indexOf('const updateDeal = async'))
    const body = update.slice(0, update.indexOf('const deleteDeal'))
    expect(body).toContain('probability: STAGES.find(s => s.key === deal.stage)?.probability ?? deal.probability ?? 50')
  })
})


describe('Sarah stops old-account requests during history context changes', () => {
  const askAvenizeSource = readFileSync(resolve(root, 'src/pages/AskAvenize.tsx'), 'utf8')

  it('aborts an in-flight answer when the history effect is cleaned up', () => {
    const effect = askAvenizeSource.slice(askAvenizeSource.indexOf('useEffect(() => {\n    let cancelled = false'))
    const cleanup = effect.slice(effect.lastIndexOf('return () => {'))
    expect(cleanup).toContain('cancelled = true')
    expect(cleanup).toContain('inFlight.current?.abort()')
  })
})


describe('CRM Lost-stage probability stays visibly zero', () => {
  it('preserves zero when selecting Lost in the deal editor', () => {
    expect(crm).toContain("probability: STAGES.find(s => s.key === e.target.value)?.probability ?? 50")
    expect(crm).not.toContain("probability: STAGES.find(s => s.key === e.target.value)?.probability || 50")
  })

  it('renders a zero probability instead of the 50% fallback on deal cards', () => {
    expect(crm).toContain('{deal.probability ?? 50}% likely')
    expect(crm).not.toContain('{deal.probability || 50}% likely')
  })
})


describe('CRM async mutations stay isolated across workspace switches', () => {
  it('tracks the currently active business independently of mutation closures', () => {
    expect(crm).toContain('const activeBusinessRef = useRef(bid)')
    expect(crm).toContain('activeBusinessRef.current = bid')
  })

  it('does not publish a deal created for the previous workspace into current state', () => {
    const addDeal = crm.slice(crm.indexOf('const addDeal = async () =>'))
    const body = addDeal.slice(0, addDeal.indexOf('const updateDeal'))
    expect(body).toContain('const mutationBusinessId = bid')
    expect(body).toContain('business_id: mutationBusinessId')
    expect(body).toContain('if (!isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) return')
  })

  it('does not publish deal updates or deletes into a newly selected workspace', () => {
    const update = crm.slice(crm.indexOf('const updateDeal = async'))
    const updateBody = update.slice(0, update.indexOf('const deleteDeal'))
    expect(updateBody).toContain(".eq('business_id', mutationBusinessId)")
    expect(updateBody).toContain('if (!isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) return')
    const remove = crm.slice(crm.indexOf('const deleteDeal = async'))
    const removeBody = remove.slice(0, remove.indexOf('const addContact'))
    expect(removeBody).toContain(".eq('business_id', mutationBusinessId)")
    expect(removeBody).toContain('if (!isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) return')
  })

  it('does not publish a contact created for the previous workspace into current state', () => {
    const addContact = crm.slice(crm.indexOf('const addContact = async'))
    const body = addContact.slice(0, addContact.indexOf('const filteredDeals'))
    expect(body).toContain('business_id: mutationBusinessId')
    expect(body).toContain('if (!isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) return')
  })

  it('resets the default My-deals filter when the active staff role changes', () => {
    expect(crm).toContain('useEffect(() => { setMineOnly(isSalesIndividual) }, [isSalesIndividual])')
  })
})


describe('CRM deal edits preserve monetary precision', () => {
  it('does not truncate decimal deal values in the edit form', () => {
    expect(crm).toContain("value: e.target.value === '' ? 0 : Number(e.target.value)")
    expect(crm).not.toContain('value: parseInt(e.target.value) || 0')
  })

  it('rejects invalid or negative values before updating a deal', () => {
    const update = crm.slice(crm.indexOf('const updateDeal = async'))
    const guard = update.slice(0, update.indexOf('try {'))
    expect(guard).toContain('!Number.isFinite(deal.value) || deal.value < 0')
    expect(guard).toContain('return')
  })
})


describe('CRM contact records support tenant-scoped editing and deletion', () => {
  it('updates a contact only inside the active business and checks the affected row', () => {
    const save = crm.slice(crm.indexOf('const addContact = async'))
    const body = save.slice(0, save.indexOf('const deleteContact'))
    expect(body).toContain(".eq('id', editingContact.id).eq('business_id', mutationBusinessId).select().maybeSingle()")
    expect(body).toContain('if (!data) throw new Error')
    expect(body).toContain('!isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)')
  })
  it('deletes contacts only inside the active business and checks the affected row', () => {
    const remove = crm.slice(crm.indexOf('const deleteContact'))
    const body = remove.slice(0, remove.indexOf('const filteredDeals'))
    expect(body).toContain(".eq('id', contact.id).eq('business_id', mutationBusinessId).select('id').maybeSingle()")
    expect(body).toContain('if (!data) throw new Error')
  })
  it('enforces contact edit and delete affordances from the CRM role matrix', () => {
    expect(crm).toContain("disabled={!canEdit(role, 'clients')}")
    expect(crm).toContain("disabled={!canDelete(role, 'clients')}")
  })
})


describe('Sarah action and approval UI is isolated across business switches', () => {
  const sarahSource = readFileSync(resolve(root, 'src/pages/AskAvenize.tsx'), 'utf8')

  it('clears pending approvals and action state before loading a new workspace', () => {
    const effect = sarahSource.slice(sarahSource.indexOf('useEffect(() => {\n    let cancelled = false'))
    const reset = effect.slice(0, effect.indexOf('if (!staff?.business_id'))
    expect(reset).toContain('setPendingApprovals([])')
    expect(reset).toContain('setExecutingIndex(null)')
    expect(reset).toContain('setReviewingRun(null)')
  })

  it('does not publish completed Sarah actions into a different workspace', () => {
    const execute = sarahSource.slice(sarahSource.indexOf('const executeTask = async'))
    const body = execute.slice(0, execute.indexOf('const requestApprovalFor'))
    expect(body).toContain('const mutationBusinessId = staff?.business_id')
    expect(body).toContain('!isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)')
  })

  it('does not publish stale approval requests or review results into a different workspace', () => {
    const request = sarahSource.slice(sarahSource.indexOf('const requestApprovalFor'))
    const requestBody = request.slice(0, request.indexOf('const reviewApproval'))
    expect(requestBody).toContain('!isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)')
    const review = sarahSource.slice(sarahSource.indexOf('const reviewApproval'))
    const reviewBody = review.slice(0, review.indexOf('const ask = async'))
    expect(reviewBody).toContain('if (!isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) return')
    expect(reviewBody).toContain('isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)')
  })
})


describe('Finance account setup enforces owner/admin authority', () => {
  it('guards default chart creation with the canonical business role helper', () => {
    const fn = migration.slice(migration.indexOf('function public.ensure_default_chart_of_accounts'))
    const body = fn.slice(0, fn.indexOf('-- 3. Bank accounts'))
    expect(body).toContain("public.has_business_role(p_business_id, ARRAY['owner','admin'])")
    expect(body).toContain("USING ERRCODE = '42501'")
    expect(body).toContain('perform public.assert_business_access(p_business_id)')
  })

  it('guards the SECURITY DEFINER bank account writer before creating ledger rows', () => {
    const fn = migration.slice(migration.indexOf('function public.create_bank_account'))
    const guard = fn.slice(0, fn.indexOf('v_account_id := public.ensure_default_chart_of_accounts'))
    expect(guard).toContain("public.has_business_role(p_business_id, ARRAY['owner','admin'])")
    expect(guard).toContain("USING ERRCODE = '42501'")
    expect(guard).toContain('perform public.assert_business_access(p_business_id)')
  })
})


describe('CRM deal ownership remains tenant-safe after creation', () => {
  it('validates owner_id on both inserts and updates and rejects cross-business owners', () => {
    const fn = migration.slice(migration.indexOf('function public.bridge_deal_owner'))
    const body = fn.slice(0, fn.indexOf('$$;'))
    expect(body).toContain("raise exception 'Deal owner must belong to the deal business.'")
    expect(body).toContain("using errcode = '42501'")
    expect(migration).toContain('before insert or update of owner_id, business_id on public.deals')
  })

  it('only defaults the creating member on insert, not on ordinary updates', () => {
    const fn = migration.slice(migration.indexOf('function public.bridge_deal_owner'))
    const body = fn.slice(0, fn.indexOf('$$;'))
    expect(body).toContain("elsif tg_op = 'INSERT' then")
  })
})


describe('Sarah actions reject A-to-B-to-A stale completions', () => {
  const sarahSource = readFileSync(resolve(root, 'src/pages/AskAvenize.tsx'), 'utf8')

  it('increments a workspace generation when the active business changes', () => {
    expect(sarahSource).toContain('useRef({ businessId: staff?.business_id ?? null, generation: 0 })')
    expect(sarahSource).toContain('generation: businessContextRef.current.generation + 1')
    expect(sarahSource).toContain('context.current.businessId === id && context.current.generation === generation')
  })

  it('captures the generation before each privileged action and validates it after awaits', () => {
    expect(sarahSource).toContain('const contextGeneration = businessContextRef.current.generation')
    expect(sarahSource).toContain('!isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)')
    expect(sarahSource).not.toContain('activeBusinessRef.current')
  })
})


describe('CRM mutations reject A-to-B-to-A stale completions', () => {
  const crmSource = readFileSync(resolve(root, 'src/pages/CRM.tsx'), 'utf8')

  it('increments a workspace generation when the active business changes', () => {
    expect(crmSource).toContain('useRef({ businessId: bid, generation: 0 })')
    expect(crmSource).toContain('generation: businessContextRef.current.generation + 1')
    expect(crmSource).toContain('context.current.businessId === id && context.current.generation === generation')
  })

  it('guards create, update, delete and contact mutations with their captured generation', () => {
    expect(crmSource).toContain('const contextGeneration = businessContextRef.current.generation')
    expect(crmSource).toContain('!isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)')
    expect(crmSource).not.toContain('activeBusinessRef.current !== mutationBusinessId')
  })
})


describe('HR attendance and leave writes preserve staff-business integrity', () => {
  it('rejects attendance rows whose staff member is missing or belongs to another business', () => {
    const fn = hrMigration.slice(hrMigration.indexOf('function public.sync_legacy_attendance_writer'))
    const body = fn.slice(0, fn.indexOf('$$;'))
    expect(body).toContain('Attendance must reference a valid business staff member.')
    expect(body).toContain('Attendance staff and business must match.')
    expect(body).toContain('new.business_id is distinct from v_business_id')
  })

  it('revalidates leave-request tenant ownership when staff or business changes', () => {
    const fn = hrMigration.slice(hrMigration.indexOf('function public.bridge_leave_request_tenant'))
    const body = fn.slice(0, fn.indexOf('$$;'))
    expect(body).toContain('A leave request must reference a valid business staff member.')
    expect(body).toContain('new.business_id is distinct from v_business_id')
    expect(hrMigration).toContain('before insert or update of staff_id, business_id, total_days, days_requested on public.leave_requests')
  })
})


describe('CRM reads reject stale workspace work before effect cleanup', () => {
  const crmSource = readFileSync(resolve(root, 'src/pages/CRM.tsx'), 'utf8')

  it('captures the workspace generation for CRM list and owner lookups', () => {
    const load = crmSource.slice(crmSource.indexOf('const loadData = async'))
    expect(load).toContain('const contextGeneration = businessContextRef.current.generation')
    expect(load).toContain('const requestedBusinessId = bid')
    expect(load).toContain('!isBusinessContextCurrent(businessContextRef,requestedBusinessId, contextGeneration)')
    const ownerEffect = crmSource.slice(crmSource.indexOf('useEffect(() => {\n    let cancelled = false'))
    expect(ownerEffect).toContain('const contextGeneration = businessContextRef.current.generation')
    expect(ownerEffect).toContain('!cancelled && isBusinessContextCurrent(businessContextRef,bid, contextGeneration)')
  })
})

describe('Sarah history and chat reject stale work before effect cleanup', () => {
  const sarahSource = readFileSync(resolve(root, 'src/pages/AskAvenize.tsx'), 'utf8')

  it('guards history results and loading completion with the captured workspace generation', () => {
    const historyEffect = sarahSource.slice(sarahSource.indexOf('useEffect(() => {\n    let cancelled = false'))
    expect(historyEffect).toContain('const contextGeneration = businessContextRef.current.generation')
    expect(historyEffect).toContain('cancelled || !isCurrentHistory()')
    expect(historyEffect).toContain('!cancelled && isCurrentHistory()')
  })

  it('does not publish chat answers or errors after a workspace generation changes', () => {
    const ask = sarahSource.slice(sarahSource.indexOf('const ask = async (question: string)'))
    expect(ask).toContain('const isCurrentTurn = () => Boolean(requestedBusinessId && isBusinessContextCurrent(businessContextRef,requestedBusinessId, contextGeneration))')
    expect(ask).toContain("if (!isCurrentTurn()) return\n      console.error('[ask-avenize]'")
  })
})


describe('Sarah request controllers remain owned by their originating turn', () => {
  const sarahSource = readFileSync(resolve(root, 'src/pages/AskAvenize.tsx'), 'utf8')

  it('does not let an older aborted turn clear a newer in-flight controller', () => {
    const ask = sarahSource.slice(sarahSource.indexOf('const ask = async (question: string)'))
    const finalizer = ask.slice(ask.indexOf('    } finally {'), ask.indexOf('\n    }\n  }', ask.indexOf('    } finally {')))
    expect(finalizer).toContain('if (inFlight.current === controller) inFlight.current = null')
    expect(finalizer).not.toContain('inFlight.current = null\n')
  })
})


describe('Sarah retry and clear actions preserve conversation turn integrity', () => {
  const sarahSource = readFileSync(resolve(root, 'src/pages/AskAvenize.tsx'), 'utf8')

  it('removes the failed assistant response and its matching user prompt before retrying', () => {
    const retry = sarahSource.slice(sarahSource.indexOf('const retry = (index: number)'), sarahSource.indexOf('const clearConversation'))
    expect(retry).toContain('if (i === index) return false')
    expect(retry).toContain('if (i === index - 1 && message.role === \'user\') return false')
    expect(retry).toContain('void ask(failed.question)')
  })

  it('aborts the active Sarah request when clearing the conversation', () => {
    const clear = sarahSource.slice(sarahSource.indexOf('const clearConversation'), sarahSource.indexOf('const openObject'))
    expect(clear).toContain('inFlight.current?.abort()')
    expect(clear).toContain('setMessages([])')
    expect(sarahSource).toContain('onClick={clearConversation}')
  })
})


describe('CRM tenant-bound UI resets on workspace switches', () => {
  const crmSource = readFileSync(resolve(root, 'src/pages/CRM.tsx'), 'utf8')

  it('clears prior tenant records, edit targets and unsaved forms before loading the next workspace', () => {
    const effect = crmSource.slice(crmSource.indexOf('// Never leave another workspace'), crmSource.indexOf('const loadData = async'))
    expect(effect).toContain('setDeals([])')
    expect(effect).toContain('setContacts([])')
    expect(effect).toContain('setEditingDeal(null)')
    expect(effect).toContain('setEditingContact(null)')
    expect(effect).toContain('setShowAddDeal(false)')
    expect(effect).toContain('setShowAddContact(false)')
    expect(effect).toContain("setNewDealForm({ title: '', contact_name: '', contact_email: '', contact_phone: '', value: '', stage: 'active', notes: '' })")
    expect(effect).toContain("setNewContactForm({ full_name: '', email: '', phone: '', company: '' })")
  })
})


describe('Sarah clear conversation removes persisted history', () => {
  const clearSource = readFileSync(resolve(root, 'src/pages/AskAvenize.tsx'), 'utf8')
  it('deletes the signed-in user history before clearing the visible conversation', () => {
    const clear = clearSource.slice(clearSource.indexOf('const clearConversation = async'))
    const body = clear.slice(0, clear.indexOf('const openObject'))
    expect(body).toContain("from('copilot_messages').delete().eq('user_id', staff.user_id)")
    expect(body.indexOf("from('copilot_messages').delete()")).toBeLessThan(body.indexOf('setMessages([])'))
    expect(body).toContain('if (error)')
    expect(body).toContain("showToast('Your saved conversation could not be cleared. Please try again.', 'error')")
  })
})


describe('Sarah follows the selected subsidiary with server-side membership validation', () => {
  const sarahPage = readFileSync(resolve(root, 'src/pages/AskAvenize.tsx'), 'utf8')
  const orchestrator = readFileSync(resolve(root, 'src/lib/sarahOrchestrator.ts'), 'utf8')
  const adjudication = readFileSync(resolve(root, 'src/lib/sarahAdjudication.ts'), 'utf8')
  const businessContext = readFileSync(resolve(root, 'supabase/functions/_shared/sarah-business-context.ts'), 'utf8')
  const searchMigration = readFileSync(resolve(root, 'supabase/migrations/20261117194500_business_search_selected_business.sql'), 'utf8')
  const answerFunction = readFileSync(resolve(root, 'supabase/functions/ask-avenize/index.ts'), 'utf8')

  it('uses the active subsidiary for chat, history, approvals, and clear-history operations', () => {
    expect(sarahPage).toContain('const activeBusinessId = useActiveBusinessId(staff)')
    expect(sarahPage).toContain(".eq('business_id', requestedBusinessId)")
    expect(sarahPage).toContain('business_id: requestedBusinessId')
    expect(sarahPage).toContain("const requestedBusinessId = activeBusinessId ?? null")
    expect(sarahPage).toContain(".eq('business_id', requestedBusinessId)")
    expect(sarahPage).toContain('if (!isCurrentClear()) return')
  })

  it('passes the selected business to every Sarah orchestration request', () => {
    expect(orchestrator).toContain("body:{question,permissions,business_id:businessId}")
    expect(orchestrator).toContain("body:{operation:'request',question,node_id:nodeId,action,intent,business_id:businessId}")
    expect(orchestrator).toContain("body:{question,node_id:nodeId,action,run_id:runId,business_id:businessId}")
    expect(adjudication).toContain("body:{question:q,business_id:businessId}")
  })

  it('validates the selected business against the authenticated accessible-business RPC', () => {
    expect(businessContext).toContain("client.rpc('get_current_accessible_businesses')")
    expect(businessContext).toContain("accessible.some((row: any) => row.business_id === businessId)")
    expect(businessContext).toContain("throw new Error('The selected business is not accessible to this account.')")
    expect(searchMigration).toContain('public.get_current_accessible_businesses()')
    expect(searchMigration).toContain('p_business_id UUID DEFAULT NULL')
    expect(searchMigration).toContain('DROP FUNCTION IF EXISTS public.business_search(TEXT, TEXT[], INT);')
    expect(answerFunction).toContain('p_business_id: ctx.businessId')
    expect(answerFunction).toContain(".eq('business_id',businessId).lt('due_date'")
  })

  it('uses the shared server-side resolver in every Sarah endpoint that reads or changes business data', () => {
    for (const path of [
      'supabase/functions/ask-avenize/index.ts',
      'supabase/functions/sarah-plan/index.ts',
      'supabase/functions/sarah-adjudicate/index.ts',
      'supabase/functions/sarah-execute/index.ts',
      'supabase/functions/sarah-approval/index.ts',
    ]) {
      const source = readFileSync(resolve(root, path), 'utf8')
      expect(source, path).toContain('resolveSarahBusinessContext')
      expect(source, path).toContain(path.endsWith('sarah-execute/index.ts') ? 'b?.business_id' : 'body?.business_id')
      if (path.endsWith('sarah-execute/index.ts')) {
        expect(source, path).toContain('b?.business_id, true')
      }
      if (path.endsWith('sarah-approval/index.ts')) {
        expect(source, path).toContain('body?.business_id, true')
      }
    }
  })
})


describe('Sarah daily quota is atomic and tenant-authorized', () => {
  const quotaMigration = readFileSync(
    resolve(root, 'supabase/migrations/20261117210000_sarah_atomic_daily_quota.sql'),
    'utf8',
  )
  const askFunction = readFileSync(resolve(root, 'supabase/functions/ask-avenize/index.ts'), 'utf8')

  it('atomically reserves one daily question slot per business and UTC date', () => {
    expect(quotaMigration).toContain('PRIMARY KEY (business_id, usage_date)')
    expect(quotaMigration).toContain('ON CONFLICT (business_id, usage_date)')
    expect(quotaMigration).toContain('question_count < p_limit')
    expect(quotaMigration).toContain("now() AT TIME ZONE 'UTC'")
  })

  it('requires access to the selected business and denies direct quota-table access', () => {
    expect(quotaMigration).toContain('get_current_accessible_businesses()')
    expect(quotaMigration).toContain("USING ERRCODE = '42501'")
    expect(quotaMigration).toContain('REVOKE ALL ON TABLE public.sarah_daily_usage FROM PUBLIC, anon, authenticated')
  })

  it('fails closed if quota cannot be checked or the chat transcript cannot be persisted', () => {
    expect(askFunction).toContain("userClient.rpc('consume_sarah_daily_quota'")
    expect(askFunction).toContain("if(quotaError)")
    expect(askFunction).toContain('if(quotaAllowed!==true)')
    expect(askFunction).toContain('if(persistError)')
  })
})


describe('CRM deal identity validation fails before persistence', () => {
  it('requires an active business and non-empty trimmed identity on create', () => {
    const addDeal = crm.slice(crm.indexOf('const addDeal = async'), crm.indexOf('const updateDeal = async'))
    expect(addDeal).toContain('if (!mutationBusinessId)')
    expect(addDeal).toContain('const dealTitle = newDealForm.title.trim()')
    expect(addDeal).toContain('const contactName = newDealForm.contact_name.trim()')
    expect(addDeal).toContain('if (!dealTitle || !contactName)')
    expect(addDeal.indexOf('if (!dealTitle || !contactName)')).toBeLessThan(addDeal.indexOf(".from('deals').insert"))
    expect(addDeal).toContain('title: dealTitle')
    expect(addDeal).toContain('contact_name: contactName')
  })

  it('requires an active business and non-empty trimmed identity on update', () => {
    const updateDeal = crm.slice(crm.indexOf('const updateDeal = async'), crm.indexOf('const deleteDeal'))
    expect(updateDeal).toContain('if (!mutationBusinessId)')
    expect(updateDeal).toContain('if (!deal.title.trim() || !deal.contact_name.trim())')
    expect(updateDeal.indexOf('if (!deal.title.trim()')).toBeLessThan(updateDeal.indexOf(".from('deals').update"))
    expect(updateDeal).toContain('title: deal.title.trim()')
    expect(updateDeal).toContain('contact_name: deal.contact_name.trim()')
  })
})
