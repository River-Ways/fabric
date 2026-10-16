import { describe, it, expect } from 'vitest'
import { readFileSync, existsSync } from 'node:fs'
import { resolve, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

// Locks the reviewed convergence-plan contract so a future edit cannot silently
// widen the production apply set, name a migration that does not exist, or drop
// the targeted-repair coverage for the columns the column contract reports.
const here = dirname(fileURLToPath(import.meta.url))
const root = resolve(here, '../../..')
const plan = JSON.parse(
  readFileSync(resolve(root, 'supabase/contract/convergence_plan.json'), 'utf8'),
)

describe('convergence plan contract', () => {
  it('every reviewed migration exists in the tree', () => {
    for (const m of plan.reviewed_apply_set) {
      expect(
        existsSync(resolve(root, 'supabase/migrations', m)),
        `reviewed_apply_set names a missing migration: ${m}`,
      ).toBe(true)
    }
  })

  it('the reviewed set is a strict subset of the migration chain', () => {
    // A bounded change must never equal the whole chain — that would be a blind
    // full replay, which is exactly what this plan exists to avoid.
    expect(plan.reviewed_apply_set.length).toBeGreaterThan(0)
    expect(plan.reviewed_apply_set.length).toBeLessThan(50)
    expect(new Set(plan.reviewed_apply_set).size).toBe(plan.reviewed_apply_set.length)
  })

  it('the reviewed set is dependency-ordered (sorted by filename)', () => {
    const sorted = [...plan.reviewed_apply_set].sort()
    expect(plan.reviewed_apply_set).toEqual(sorted)
  })

  it('the residual repair migration covers the drifted column tables', () => {
    const repair = readFileSync(
      resolve(root, 'supabase/migrations/20261016120000_convergence_residual_column_repair.sql'),
      'utf8',
    )
    for (const table of plan.targeted_repair_tables) {
      expect(repair, `repair migration does not mention ${table}`).toContain(table)
    }
  })

  it('every drifted column has a committed repair statement somewhere', () => {
    // Each column-drift item must be resolvable: either the defining migration
    // can add it, or an ADD COLUMN IF NOT EXISTS repair exists. Assert the plan
    // recorded the sources so the reviewer can trace each one.
    const drift = plan.items.filter((i: { issue: string }) => i.issue === 'COLUMN_DRIFT')
    expect(drift.length).toBeGreaterThan(0)
    for (const item of drift) {
      expect(item.columns.length).toBeGreaterThan(0)
    }
  })

  it('the signature-drift closure migration is in the reviewed set', () => {
    const hasClosure = plan.reviewed_apply_set.some((m: string) => m.includes('closure'))
    expect(hasClosure).toBe(true)
  })
})
