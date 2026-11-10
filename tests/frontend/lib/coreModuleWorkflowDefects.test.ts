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

describe('CRM deals record an owner so "My deals" is never empty', () => {
  it('addDeal sends owner_id', () => {
    const insert = crm.slice(crm.indexOf("from('deals').insert("))
    const body = insert.slice(0, insert.indexOf('}).select()'))
    expect(body).toContain('owner_id: staff?.id')
  })

  it('the My-deals filter only matches a column that exists (owner_id)', () => {
    const filter = crm.slice(crm.indexOf('const filteredDeals'))
    const body = filter.slice(0, filter.indexOf('const filteredContacts'))
    expect(body).toContain('d.owner_id === staff?.id')
    // deals has no assignee_id column; matching it was dead code.
    expect(body).not.toContain('d.assignee_id')
  })

  it('the migration backfills owner_id server-side for every caller', () => {
    expect(migration).toContain('bridge_deal_owner')
    expect(migration).toContain('before insert on public.deals')
    expect(migration).toContain('new.owner_id := v_staff_id')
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
  })
})
