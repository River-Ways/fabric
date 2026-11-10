import { describe, it, expect } from 'vitest'
import { TOOLS } from '../../../src/lib/useToolAccess'
import {
  CAPABILITY_AREAS,
  EXPLORER_MODULE_KEYS,
  FABRICATION_MARKERS,
  REGISTRATION_STEPS,
} from '../../../src/lib/productExplorer'

/**
 * /experience is a real-customer exploration surface, not a demo. These lock
 * the two properties that keep it honest:
 *   1. every module it names actually exists in the product, and
 *   2. it never reintroduces a fabricated business.
 */

const CATALOG_KEYS = new Set(TOOLS.map((tool) => tool.key as string))

describe('productExplorer content', () => {
  it('names only modules that exist in the real tool catalog', () => {
    for (const area of CAPABILITY_AREAS) {
      for (const key of area.modules) {
        expect(CATALOG_KEYS.has(key), `unknown module "${key}" in area "${area.id}"`).toBe(true)
      }
    }
  })

  it('exposes a unique module key list that matches the union of the areas', () => {
    const union = new Set(CAPABILITY_AREAS.flatMap((area) => area.modules))
    expect(EXPLORER_MODULE_KEYS.length).toBe(union.size)
    expect(new Set(EXPLORER_MODULE_KEYS).size).toBe(EXPLORER_MODULE_KEYS.length)
  })

  it('gives every area a problem, at least one capability, and a day-one empty state', () => {
    expect(CAPABILITY_AREAS.length).toBeGreaterThanOrEqual(5)
    for (const area of CAPABILITY_AREAS) {
      expect(area.id).toMatch(/^[a-z-]+$/)
      expect(area.label.length).toBeGreaterThan(0)
      expect(area.question.length).toBeGreaterThan(0)
      expect(area.problem.length).toBeGreaterThan(20)
      expect(area.capabilities.length).toBeGreaterThan(0)
      expect(area.modules.length).toBeGreaterThan(0)
      // The honest empty state is the point of this surface: it must say what
      // the customer sees BEFORE they add data, and what to do first.
      expect(area.dayOne.empty.length).toBeGreaterThan(20)
      expect(area.dayOne.firstStep.length).toBeGreaterThan(0)
    }
  })

  it('uses unique area ids', () => {
    const ids = CAPABILITY_AREAS.map((area) => area.id)
    expect(new Set(ids).size).toBe(ids.length)
  })

  it('describes registration as a real flow ending in the customer\u2019s own data', () => {
    expect(REGISTRATION_STEPS.length).toBeGreaterThanOrEqual(3)
    const text = REGISTRATION_STEPS.map((step) => `${step.step} ${step.detail}`).join(' ').toLowerCase()
    expect(text).toContain('business')
    expect(text).toContain('empty')
  })

  it('contains no fabricated-business content anywhere', () => {
    const haystack = JSON.stringify({ CAPABILITY_AREAS, REGISTRATION_STEPS }).toLowerCase()
    for (const marker of FABRICATION_MARKERS) {
      expect(haystack.includes(marker), `fabrication marker "${marker}" reintroduced`).toBe(false)
    }
  })

  it('states no invented currency amounts or headcounts', () => {
    const haystack = JSON.stringify(CAPABILITY_AREAS)
    // A currency symbol or a figure like "42 employees" would signal a demo
    // record. The explorer describes capabilities, never numbers.
    expect(haystack).not.toMatch(/[₦$€£]\s?\d/)
    expect(haystack).not.toMatch(/\b\d+\s?(employees|staff|customers|invoices)\b/i)
  })
})
