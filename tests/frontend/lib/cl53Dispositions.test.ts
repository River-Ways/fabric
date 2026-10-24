import { describe, it, expect } from 'vitest'
import { execFileSync } from 'node:child_process'
import { existsSync, readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const ROOT = resolve(__dirname, '../../..')
const DISPOSITIONS = resolve(ROOT, 'docs/operations/CL53_DISPOSITIONS.json')
const CLASSIFICATION = resolve(ROOT, 'docs/operations/CL53_CONTRACT_SCOPE_CLASSIFICATION.json')
const RECORDER = resolve(ROOT, 'scripts/record_cl53_dispositions.py')

const HAS_POSIX = process.platform !== 'win32'

/**
 * Locks the CL-53 disposition record.
 *
 * The record exists so a product decision ("restore or retire this object?") is
 * never silently replaced by an engineering default. Two properties have to hold
 * or the record stops being trustworthy:
 *
 *   1. It covers EVERY object the measurement says is still absent. A record
 *      that quietly drops rows would look like a smaller gap.
 *   2. Every row's owner decision is PENDING. If an agent ever writes "retire"
 *      or "restore" into this file without a product owner deciding, that is the
 *      exact failure the record was built to prevent.
 */
describe('CL-53 disposition record', () => {
  const dispositions = JSON.parse(readFileSync(DISPOSITIONS, 'utf8'))
  const classification = JSON.parse(readFileSync(CLASSIFICATION, 'utf8'))
  const stillAbsent: string[] = classification.rows
    .filter((r: { classification: string }) => r.classification === 'still_absent')
    .map((r: { object: string }) => r.object)

  it('covers every still-absent object in the measurement', () => {
    const recorded = new Set(dispositions.dispositions.map((d: { object: string }) => d.object))
    const missing = stillAbsent.filter((o) => !recorded.has(o))
    expect(missing).toEqual([])
    // And the reverse: no phantom rows for objects that are no longer absent.
    const extra = [...recorded].filter((o) => !stillAbsent.includes(o))
    expect(extra).toEqual([])
  })

  it('keeps every owner decision PENDING — no silent retire or restore', () => {
    const decided = dispositions.dispositions
      .filter((d: { owner_decision: string }) => d.owner_decision !== 'PENDING')
      .map((d: { object: string; owner_decision: string }) => `${d.object}=${d.owner_decision}`)
    expect(decided).toEqual([])
  })

  it('classifies every row as RESTORE_PAIRED or RETIRE_SAFE', () => {
    const allowed = new Set(['RESTORE_PAIRED', 'RETIRE_SAFE'])
    const bad = dispositions.dispositions
      .filter((d: { engineering_determination: string }) => !allowed.has(d.engineering_determination))
      .map((d: { object: string; engineering_determination: string }) => `${d.object}=${d.engineering_determination}`)
    expect(bad).toEqual([])
  })

  it('the summary counts agree with the rows', () => {
    const s = dispositions.summary
    expect(s.total).toBe(dispositions.dispositions.length)
    expect(s.total).toBe(stillAbsent.length)
    expect(s.restore_paired + s.retire_safe).toBe(s.total)
    expect(s.owner_decision_pending).toBe(s.total)
    expect(s.restore_paired).toBe(
      dispositions.dispositions.filter((d: { engineering_determination: string }) => d.engineering_determination === 'RESTORE_PAIRED').length,
    )
  })

  it.skipIf(!HAS_POSIX)('regenerating the record is deterministic (no drift)', () => {
    if (!existsSync(RECORDER)) return
    const before = readFileSync(DISPOSITIONS, 'utf8')
    execFileSync('python3', [RECORDER], { cwd: ROOT })
    const after = readFileSync(DISPOSITIONS, 'utf8')
    expect(after).toBe(before)
  })
})
