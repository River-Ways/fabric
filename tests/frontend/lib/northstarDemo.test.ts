import { describe, it, expect } from 'vitest'
import {
  BUSINESS,
  CASH_TREND,
  CUSTOMERS,
  DEALS,
  INVOICES,
  PROJECTS,
  STAFF,
  TASKS,
  STAGES,
  atRiskMilestone,
  attentionItems,
  blockingTask,
  dealForProject,
  formatMoney,
  formatMoneyShort,
  getCustomer,
  getStaff,
  invoiceTotal,
  invoicesForCustomer,
  invoicesForProject,
  moneySummaryForProject,
  nextBestAction,
  projectsForCustomer,
  tasksForProject,
  tasksForStaff,
} from '../../../src/lib/northstarDemo'

// The Experience page's whole claim is "everything is connected". These tests
// make that claim checkable: every relationship the page renders is asserted
// here, so a broken reference (a project pointing at a missing customer, an
// invoice pointing at a missing project) fails a test instead of rendering a
// blank panel a visitor would read as a bug.

describe('northstar demo — referential integrity', () => {
  it('every project belongs to a real customer and a real deal', () => {
    for (const project of PROJECTS) {
      expect(getCustomer(project.customerId), `${project.id} → customer`).toBeDefined()
      expect(dealForProject(project.id), `${project.id} → deal`).toBeDefined()
    }
  })

  it('every task belongs to a real project and a real staff member', () => {
    for (const task of TASKS) {
      expect(PROJECTS.some((p) => p.id === task.projectId), `${task.id} → project`).toBe(true)
      expect(getStaff(task.ownerId), `${task.id} → owner`).toBeDefined()
    }
  })

  it('every invoice belongs to a real customer and a real project', () => {
    for (const invoice of INVOICES) {
      expect(getCustomer(invoice.customerId), `${invoice.id} → customer`).toBeDefined()
      expect(PROJECTS.some((p) => p.id === invoice.projectId), `${invoice.id} → project`).toBe(true)
    }
  })

  it('every milestone id is unique within its project', () => {
    for (const project of PROJECTS) {
      const ids = project.milestones.map((m) => m.id)
      expect(new Set(ids).size, `${project.id} milestone ids`).toBe(ids.length)
    }
  })

  it('project progress is within 0..100 and every milestone too', () => {
    for (const project of PROJECTS) {
      expect(project.progress).toBeGreaterThanOrEqual(0)
      expect(project.progress).toBeLessThanOrEqual(100)
      for (const milestone of project.milestones) {
        expect(milestone.progress).toBeGreaterThanOrEqual(0)
        expect(milestone.progress).toBeLessThanOrEqual(100)
      }
    }
  })
})

describe('northstar demo — relationship helpers', () => {
  it('projectsForCustomer returns only that customer’s work', () => {
    const projects = projectsForCustomer('acme')
    expect(projects.length).toBeGreaterThan(0)
    expect(projects.every((p) => p.customerId === 'acme')).toBe(true)
  })

  it('tasksForProject returns only that project’s tasks, blockers first', () => {
    const tasks = tasksForProject('acme-rollout')
    expect(tasks.length).toBeGreaterThan(0)
    expect(tasks.every((t) => t.projectId === 'acme-rollout')).toBe(true)
    expect(tasks[0].status).toBe('Blocked')
  })

  it('tasksForStaff returns only that member’s tasks', () => {
    const tasks = tasksForStaff('zainab')
    expect(tasks.length).toBeGreaterThan(0)
    expect(tasks.every((t) => t.ownerId === 'zainab')).toBe(true)
  })

  it('invoicesForProject and invoicesForCustomer agree with the invoice rows', () => {
    for (const invoice of INVOICES) {
      expect(invoicesForProject(invoice.projectId)).toContain(invoice)
      expect(invoicesForCustomer(invoice.customerId)).toContain(invoice)
    }
  })

  it('dealForProject resolves the origin deal of a project', () => {
    expect(dealForProject('acme-rollout')?.stage).toBe('Won')
  })

  it('atRiskMilestone and blockingTask point at the same delivery story', () => {
    expect(atRiskMilestone('acme-rollout')?.state).toBe('risk')
    expect(blockingTask('acme-rollout')?.status).toBe('Blocked')
    // The project flagged as needing attention has both a risk and a blocker.
    const project = PROJECTS.find((p) => p.id === 'acme-rollout')
    expect(project?.state).toBe('Needs attention')
  })
})

describe('northstar demo — money model is derived, not typed twice', () => {
  it('invoiceTotal sums the line items', () => {
    const invoice = INVOICES[0]
    const expected = invoice.lines.reduce((sum, line) => sum + line.amount, 0)
    expect(invoiceTotal(invoice)).toBe(expected)
  })

  it('moneySummary is internally consistent', () => {
    const summary = moneySummaryForProject('acme-rollout')
    expect(summary.outstanding).toBe(summary.invoiced - summary.paid)
    expect(summary.overdue).toBeLessThanOrEqual(summary.invoiced)
    expect(summary.paid).toBeGreaterThanOrEqual(0)
  })

  it('contracted comes from the won deal, not from the invoices', () => {
    const deal = DEALS.find((d) => d.id === 'acme-erp')
    const summary = moneySummaryForProject('acme-rollout')
    expect(summary.contracted).toBe(deal?.value)
  })

  it('draft invoices are excluded from the invoiced total', () => {
    const summary = moneySummaryForProject('acme-rollout')
    const draft = INVOICES.filter((i) => i.status === 'Draft')
    expect(draft.length).toBeGreaterThan(0)
    const nonDraft = INVOICES.filter((i) => i.status !== 'Draft').reduce((s, i) => s + invoiceTotal(i), 0)
    expect(summary.invoiced).toBe(nonDraft)
  })

  it('margin is a real percentage of contracted value', () => {
    const summary = moneySummaryForProject('acme-rollout')
    expect(summary.marginPct).toBeGreaterThan(0)
    expect(summary.marginPct).toBeLessThan(100)
  })
})

describe('northstar demo — the attention + next-action story', () => {
  it('every attention item names a stage that exists', () => {
    const stageIds = STAGES.map((s) => s.id)
    for (const item of attentionItems()) {
      expect(stageIds, `${item.id} relates to a real stage`).toContain(item.relatesTo)
    }
  })

  it('the overdue signal cites the same figure the money model computes', () => {
    const overdue = attentionItems().find((item) => item.id === 'a3')
    const summary = moneySummaryForProject('acme-rollout')
    expect(overdue?.detail).toContain(formatMoney(summary.overdue))
  })

  it('the next best action names a real owner and a real stage', () => {
    const action = nextBestAction()
    expect(STAFF.some((s) => s.name === action.owner)).toBe(true)
    expect(STAGES.map((s) => s.id)).toContain(action.relatesTo)
  })

  it('the next best action reason references the actual blocking task', () => {
    const blocker = blockingTask('acme-rollout')
    expect(nextBestAction().reason).toContain(blocker!.name)
  })
})

describe('northstar demo — formatting + isolation invariants', () => {
  it('formatMoney uses the naira symbol and thousands separators', () => {
    expect(formatMoney(2400000)).toBe('₦2,400,000')
  })

  it('formatMoneyShort abbreviates millions and thousands', () => {
    expect(formatMoneyShort(2400000)).toBe('₦2.4m')
    expect(formatMoneyShort(620000)).toBe('₦620k')
    expect(formatMoneyShort(480)).toBe('₦480')
  })

  it('the dataset is a fixed, non-empty scenario', () => {
    expect(BUSINESS.name).toBe('Northstar Consulting')
    expect(CUSTOMERS.length).toBeGreaterThan(0)
    expect(PROJECTS.length).toBeGreaterThan(0)
    expect(TASKS.length).toBeGreaterThan(0)
    expect(INVOICES.length).toBeGreaterThan(0)
    expect(STAFF.length).toBeGreaterThan(0)
    expect(STAGES.length).toBe(6)
    expect(CASH_TREND.length).toBeGreaterThan(0)
  })

  it('has no network or Supabase coupling (the demo can never touch a tenant)', () => {
    // A static guarantee: the module is pure data + pure functions. If someone
    // wires it to a data source, this assertion forces the change to be
    // deliberate and reviewed rather than accidental.
    const source = require('node:fs').readFileSync(
      require('node:path').resolve(__dirname, '../../../src/lib/northstarDemo.ts'),
      'utf8',
    )
    // Assert against real coupling (an import or a data call), not the word in
    // the module's own documentation comment.
    expect(source).not.toMatch(/from\s+['"][^'"]*supabase/i)
    expect(source).not.toMatch(/\.(?:from|rpc)\s*\(/)
    expect(source).not.toMatch(/\bfetch\s*\(/)
    expect(source).not.toMatch(/createClient/)
  })
})
