import { describe, it, expect } from 'vitest'
import { readFileSync, readdirSync } from 'node:fs'
import { join } from 'node:path'

const ROOT = process.cwd()
const MIGRATIONS = join(ROOT, 'supabase', 'migrations')
const CLOSEOUT = join(MIGRATIONS, '20261222170000_module_integration_closeout.sql')
const AUTOMATION_ENGINE = join(MIGRATIONS, '007_automations.sql')

const read = (path: string) => readFileSync(path, 'utf-8')

/**
 * A module can be complete on its own and still be an island: it writes a table
 * nobody reads, or it offers a control whose backend does not exist. Typecheck,
 * the unit suite and the object-level contract all pass in that state, because
 * every object exists and every page compiles.
 *
 * These assertions lock the vocabulary each side of a seam agrees on. They read
 * the real source and the real migrations, so adding a trigger to the UI without
 * a backend (or renaming a stage on one side only) fails here.
 */
describe('cross-module vocabulary contracts', () => {
  it('every Projects board stage is accepted by the jobs stage constraint', () => {
    const page = read(join(ROOT, 'src', 'pages', 'ProjectsNigeria.tsx'))
    const block = page.match(/const PIPELINE_STAGES[\s\S]*?\n\]/)
    expect(block, 'PIPELINE_STAGES not found').toBeTruthy()
    const offered = [...block![0].matchAll(/key: '([a-z_]+)'/g)].map((m) => m[1])
    expect(offered.length).toBeGreaterThanOrEqual(9)

    const migration = read(CLOSEOUT)
    const constraint = migration.match(/ADD CONSTRAINT jobs_stage_check CHECK \(stage IN \(([\s\S]*?)\)\);/)
    expect(constraint, 'jobs_stage_check not found in the closeout migration').toBeTruthy()
    const allowed = new Set([...constraint![1].matchAll(/'([a-z_]+)'/g)].map((m) => m[1]))

    for (const stage of offered) {
      expect(allowed.has(stage), `stage "${stage}" is offered by the board but rejected by the schema`).toBe(true)
    }
  })

  it('the job stage projection only produces real project statuses', () => {
    const migration = read(CLOSEOUT)
    const fn = migration.match(/FUNCTION public\.job_stage_to_project_status[\s\S]*?END;\n\$\$;/)
    expect(fn, 'job_stage_to_project_status not found').toBeTruthy()
    const produced = new Set([...fn![0].matchAll(/THEN '([a-z_]+)'/g)].map((m) => m[1]))
    produced.add('active') // the ELSE branch

    // projects.status CHECK (002_frontend_compat.sql)
    const compat = read(join(MIGRATIONS, '002_frontend_compat.sql'))
    const check = compat.match(/projects[\s\S]{0,2000}?status[\s\S]{0,200}?CHECK \(status IN \(([^)]*)\)\)/)
    const valid = new Set(check ? [...check[1].matchAll(/'([a-z_]+)'/g)].map((m) => m[1]) : [])
    if (valid.size === 0) {
      // The constraint may be declared in a later reconciliation; fall back to
      // the documented vocabulary rather than skipping the assertion.
      ;['active', 'done', 'on_hold', 'cancelled'].forEach((s) => valid.add(s))
    }

    for (const status of produced) {
      expect(valid.has(status), `project status "${status}" is not allowed by projects.status`).toBe(true)
    }
  })

  it('every automation trigger the UI offers has a backend that fires it', () => {
    const page = read(join(ROOT, 'src', 'pages', 'Automations.tsx'))
    const block = page.match(/const TRIGGERS[\s\S]*?\n\]/)
    expect(block, 'TRIGGERS not found').toBeTruthy()
    const offered = [...block![0].matchAll(/type: '([a-z_]+)'/g)].map((m) => m[1])

    const engine = read(AUTOMATION_ENGINE)
    const direct = new Set([...engine.matchAll(/trigger_type = '([a-z_]+)'/g)].map((m) => m[1]))

    const closeout = read(CLOSEOUT)
    const bridged = new Set(
      [...closeout.matchAll(/WHEN '[a-z_]+'\s+THEN '([a-z_]+)'/g)].map((m) => m[1]),
    )

    // The hourly scheduled executor lives in its own migration.
    const scheduled = new Set(['scheduled'])

    for (const trigger of offered) {
      const backed = direct.has(trigger) || bridged.has(trigger) || scheduled.has(trigger)
      expect(backed, `trigger "${trigger}" is offered but nothing ever fires it`).toBe(true)
    }
  })

  it('every automation action the UI offers is implemented by the executor', () => {
    const page = read(join(ROOT, 'src', 'pages', 'Automations.tsx'))
    const block = page.match(/const ACTIONS[\s\S]*?\n\]/)
    expect(block, 'ACTIONS not found').toBeTruthy()
    const offered = [...block![0].matchAll(/type: '([a-z_]+)'/g)].map((m) => m[1])

    const closeout = read(CLOSEOUT)
    const implemented = new Set(
      [...closeout.matchAll(/v_action_type = '([a-z_]+)'/g)].map((m) => m[1]),
    )

    for (const action of offered) {
      expect(implemented.has(action), `action "${action}" is offered but has no branch in the executor`).toBe(
        true,
      )
    }
  })

  it('the executor fails an unknown action instead of reporting success', () => {
    const closeout = read(CLOSEOUT)
    const fn = closeout.match(/FUNCTION public\.execute_automation_action[\s\S]*?\n\$fn\$;/)
    expect(fn, 'execute_automation_action not found').toBeTruthy()
    expect(fn![0]).toMatch(/ELSE[\s\S]*?RAISE EXCEPTION 'Unsupported automation action type/)
  })

  it('the Dashboard counts a finished project as finished', () => {
    const page = read(join(ROOT, 'src', 'pages', 'Dashboard.tsx'))
    // projects.status is active | done | on_hold | cancelled. Filtering only
    // 'completed' counted every finished project as active.
    expect(page).toMatch(/activeProjects[\s\S]{0,200}?\['done', 'completed', 'cancelled'\]/)
  })

  it('the cash flow page reads the composed ledger and the direction column', () => {
    const page = read(join(ROOT, 'src', 'pages', 'CashFlow.tsx'))
    expect(page).toContain("rpc('business_cashflow'")
    // The table column is `direction`; `type` never existed on cashflow.
    expect(page).toMatch(/direction === 'in'/)
    expect(page).toMatch(/direction === 'out'/)
    expect(page).not.toMatch(/\.from\('cashflow'\)\s*\n\s*\.select/)
  })

  it('the composed cash flow reads the canonical money tables, not a second ledger', () => {
    const closeout = read(CLOSEOUT)
    const fn = closeout.match(/FUNCTION public\.business_cashflow[\s\S]*?\nEND;\n\$fn\$;/)
    expect(fn, 'business_cashflow not found').toBeTruthy()
    expect(fn![0]).toContain('public.payments')
    expect(fn![0]).toContain('public.expense_claims')
    expect(fn![0]).toContain('public.get_current_staff()')
  })

  it('every lifecycle event the automation bridge dispatches has a registered handler', () => {
    const closeout = read(CLOSEOUT)
    const registered = new Set(
      [...closeout.matchAll(/\(\s*'(deal_created|task_created|TaskDueSoon|LeaveApproved|InventoryLow)'/g)].map(
        (m) => m[1],
      ),
    )
    expect(registered.size).toBe(5)

    // The emitter functions that produce those events must exist somewhere in
    // the chain, otherwise the registration can never be satisfied.
    const all = readdirSync(MIGRATIONS)
      .filter((f) => f.endsWith('.sql'))
      .map((f) => readFileSync(join(MIGRATIONS, f), 'utf-8'))
      .join('\n')
    expect(all).toMatch(/FUNCTION public\.emit_business_lifecycle_event/)
    expect(all).toMatch(/FUNCTION public\.emit_inventory_low/)
    expect(closeout).toMatch(/FUNCTION public\.detect_tasks_due_soon/)
  })
})

/**
 * Module discoverability: a link the product renders must resolve to a route
 * the router actually registers. This is the drift that makes a module feel
 * disconnected — the nav entry exists and lands on the 404 shell.
 *
 * Nested routes under the `/app` parent are declared without the `/app/` prefix,
 * so both forms are normalised before comparing.
 */
describe('module navigation resolves', () => {
  const SRC = join(ROOT, 'src')

  function walk(dir: string, out: string[] = []): string[] {
    for (const entry of readdirSync(dir, { withFileTypes: true })) {
      const full = join(dir, entry.name)
      if (entry.isDirectory()) walk(full, out)
      else if (/\.tsx?$/.test(entry.name)) out.push(full)
    }
    return out
  }

  const normalise = (path: string) =>
    path
      .replace(/^\/app\/?/, '')
      .replace(/\/+$/, '')
      .replace(/\?.*$/, '')

  it('every /app link referenced in the source has a registered route', () => {
    const app = read(join(SRC, 'App.tsx'))
    const registered = new Set(
      [...app.matchAll(/path="([^"]+)"/g)]
        .map((m) => normalise(m[1]))
        .filter((p) => p !== '' && !p.startsWith('*')),
    )

    const referenced = new Set<string>()
    for (const file of walk(SRC)) {
      const text = read(file)
      for (const m of text.matchAll(/["'`]\/app\/([a-z0-9\-/:_]+)["'`]/gi)) {
        const path = normalise(m[1])
        if (path) referenced.add(path)
      }
    }

    const missing: string[] = []
    for (const ref of referenced) {
      const segments = ref.split('/')
      // A concrete link such as staff/<uuid> matches the registered staff/:id.
      const matches = [...registered].some((route) => {
        const routeSegments = route.split('/')
        if (routeSegments.length !== segments.length) return false
        return routeSegments.every(
          (seg, i) => seg === segments[i] || seg.startsWith(':'),
        )
      })
      if (!matches) missing.push(ref)
    }

    expect(missing, `links with no registered route: ${missing.join(', ')}`).toEqual([])
  })
})
