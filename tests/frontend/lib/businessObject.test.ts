import { describe, expect, it } from 'vitest'
import {
  BUSINESS_OBJECT_TYPES,
  businessObjectLabel,
  businessObjectNoun,
  businessObjectRoute,
  businessObjectTypeFromSearchType,
  humanizeSource,
  humanizeSources,
  isBusinessObjectType,
} from '../../../src/lib/businessObject'

describe('business object primitive', () => {
  it('recognises every declared type and rejects others', () => {
    for (const type of BUSINESS_OBJECT_TYPES) expect(isBusinessObjectType(type)).toBe(true)
    expect(isBusinessObjectType('invoices')).toBe(false)
    expect(isBusinessObjectType(null)).toBe(false)
    expect(isBusinessObjectType(42)).toBe(false)
  })

  it('gives every type a human label, never a raw key', () => {
    for (const type of BUSINESS_OBJECT_TYPES) {
      const label = businessObjectLabel(type)
      expect(label.length).toBeGreaterThan(0)
      expect(label).not.toContain('_')
    }
  })

  it('pluralises nouns so copy reads naturally', () => {
    expect(businessObjectNoun('invoice', 1)).toBe('invoice')
    expect(businessObjectNoun('invoice', 3)).toBe('invoices')
    expect(businessObjectNoun('person', 2)).toBe('people')
    expect(businessObjectNoun('company', 0)).toBe('companies')
  })

  it('routes to a whole-record list when no id is known', () => {
    expect(businessObjectRoute('invoice')).toBe('/app/invoices')
    expect(businessObjectRoute('person')).toBe('/app/people')
  })

  it('deep-links when a record id is supplied and escapes it', () => {
    const route = businessObjectRoute('task', 'a b&c')
    expect(route.startsWith('/app/tasks?record=')).toBe(true)
    expect(route).toContain('a%20b%26c')
    expect(route).not.toContain('a b&c')
  })

  it('maps server search types onto user-facing types', () => {
    expect(businessObjectTypeFromSearchType('staff')).toBe('person')
    expect(businessObjectTypeFromSearchType('lead')).toBe('contact')
    expect(businessObjectTypeFromSearchType('quote')).toBe('invoice')
    expect(businessObjectTypeFromSearchType('not_a_real_type')).toBeNull()
  })
})

describe('source humanization', () => {
  it('strips machine prefixes and never leaks table names', () => {
    expect(humanizeSource('metric:revenue')).toBe('Revenue')
    expect(humanizeSource('invoices')).toBe('Invoices')
    expect(humanizeSource('decision_engine')).toBe('Decision engine')
  })

  it('handles empty and malformed input without inventing a label', () => {
    expect(humanizeSource('')).toBe('')
    expect(humanizeSource('   ')).toBe('')
    expect(humanizeSources(null)).toEqual([])
    expect(humanizeSources(undefined)).toEqual([])
  })

  it('deduplicates and preserves first-seen order', () => {
    expect(humanizeSources(['metric:revenue', 'Revenue', 'invoices', null])).toEqual(['Revenue', 'Invoices'])
  })
})