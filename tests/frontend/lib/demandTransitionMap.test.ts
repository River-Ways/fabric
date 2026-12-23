import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { DEMAND_TRANSITIONS, allowedTransitions, canTransition } from '../../../src/lib/demand'

const MIGRATION = resolve(
  __dirname,
  '../../../supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_lead_to_quote_state_machine.sql',
)

// The database owns the rule; this reads it so the client map cannot drift.
// Parsing the `v_allowed := case v_from ...` blocks keeps the test honest: a
// literal copy of the map here would pass while the two disagreed.
function mapFromSql(): Record<string, Record<string, string[]>> {
  const sql = readFileSync(MIGRATION, 'utf8')
  // The same marker opens the entity lookup earlier in the function; the status
  // block is the LAST one before the map is consumed.
  const start = sql.lastIndexOf("if p_entity = 'request' then", sql.indexOf('if not (p_to_status = any (v_allowed))'))
  const end = sql.indexOf('if not (p_to_status = any (v_allowed))')
  expect(start).toBeGreaterThan(-1)
  expect(end).toBeGreaterThan(start)
  const body = sql.slice(start, end)

  // request → quote → order (the order branch is the trailing `else`).
  const a0 = 0
  const a1 = body.indexOf("elsif p_entity = 'quote' then", a0)
  const a2 = body.lastIndexOf('\n  else')
  expect(a1).toBeGreaterThan(a0)
  expect(a2).toBeGreaterThan(a1)
  const sections: string[] = [
    body.slice(a0, a1),
    body.slice(a1, a2),
    body.slice(a2),
  ]

  const names = ['request', 'quote', 'order']
  const out: Record<string, Record<string, string[]>> = {}
  sections.forEach((text, i) => {
    const row: Record<string, string[]> = {}
    const re = /when\s+'([a-z_]+)'\s+then\s+array\[([^\]]*)\]/g
    let m: RegExpExecArray | null
    while ((m = re.exec(text)) !== null) {
      row[m[1]] = m[2]
        .split(',')
        .map((s) => s.trim().replace(/^'|'$/g, ''))
        .filter(Boolean)
        .sort()
    }
    out[names[i]] = row
  })
  return out
}

const sorted = (a: string[]) => [...a].sort()

describe('demand transition map', () => {
  it('matches the state machine the database enforces', () => {
    const sqlMap = mapFromSql()
    for (const entity of ['request', 'quote', 'order'] as const) {
      const sqlRow = sqlMap[entity]
      const tsRow = DEMAND_TRANSITIONS[entity]
      const sqlStates = Object.keys(sqlRow).sort()
      const tsStates = Object.keys(tsRow)
        .filter((s) => (tsRow[s] ?? []).length > 0 || sqlRow[s] !== undefined)
        .sort()
      expect(sqlStates, `${entity}: states with moves differ`).toEqual(tsStates)
      for (const state of sqlStates) {
        expect(sorted(tsRow[state] ?? []), `${entity} ${state}`).toEqual(sorted(sqlRow[state]))
      }
    }
  })

  it('refuses to mark a quote accepted before it was sent', () => {
    expect(canTransition('quote', 'draft', 'accepted')).toBe(false)
    expect(canTransition('quote', 'draft', 'sent')).toBe(true)
  })

  it('refuses to walk a customer acceptance backwards', () => {
    expect(canTransition('quote', 'accepted', 'sent')).toBe(false)
    expect(canTransition('quote', 'accepted', 'draft')).toBe(false)
    expect(canTransition('quote', 'accepted', 'converted')).toBe(true)
  })

  it('treats terminal states as terminal', () => {
    for (const state of ['converted', 'rejected']) {
      expect(allowedTransitions('quote', state)).toEqual([])
    }
    for (const state of ['completed', 'cancelled']) {
      expect(allowedTransitions('order', state)).toEqual([])
    }
    expect(allowedTransitions('request', 'fulfilled')).toEqual([])
  })

  it('keeps the operator paths a real business needs', () => {
    expect(canTransition('request', 'new', 'reviewing')).toBe(true)
    expect(canTransition('request', 'quoted', 'accepted')).toBe(true)
    expect(canTransition('request', 'rejected', 'reviewing')).toBe(true)
    expect(canTransition('quote', 'expired', 'sent')).toBe(true)
    expect(canTransition('order', 'confirmed', 'in_fulfilment')).toBe(true)
    expect(canTransition('order', 'in_fulfilment', 'fulfilled')).toBe(true)
  })

  it('offers nothing when the current state is unknown', () => {
    expect(allowedTransitions('quote', null)).toEqual([])
    expect(allowedTransitions('quote', undefined)).toEqual([])
    expect(allowedTransitions('quote', 'not-a-status')).toEqual([])
  })
})
