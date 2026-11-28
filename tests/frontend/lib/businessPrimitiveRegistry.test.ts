import { describe, expect, it } from 'vitest'
import {
  AVENIZE_SYSTEM_PRIMITIVES,
  AVENIZE_PRIMITIVE_CONTRACTS,
  getPrimitiveContract,
  isAvenizeSystemPrimitive,
} from '../../../src/lib/businessPrimitiveRegistry'

describe('business primitive registry', () => {
  it('keeps a unique canonical primitive vocabulary', () => {
    expect(new Set(AVENIZE_SYSTEM_PRIMITIVES).size).toBe(AVENIZE_SYSTEM_PRIMITIVES.length)
  })

  it('has unique contracts for every primitive that needs a shared source', () => {
    const ids = AVENIZE_PRIMITIVE_CONTRACTS.map((contract) => contract.id)
    expect(new Set(ids).size).toBe(ids.length)
    for (const contract of AVENIZE_PRIMITIVE_CONTRACTS) {
      expect(isAvenizeSystemPrimitive(contract.id)).toBe(true)
      expect(contract.canonicalSources.length).toBeGreaterThan(0)
      expect(contract.reusableAcross.length).toBeGreaterThan(0)
    }
  })

  it('resolves key operating-system primitives', () => {
    expect(getPrimitiveContract('person')?.canonicalSources).toContain('staff')
    expect(getPrimitiveContract('relationship')?.canonicalSources).toContain('business_object_relations')
    expect(getPrimitiveContract('business_event')?.canonicalSources).toContain('business_events')
    expect(getPrimitiveContract('search')?.canonicalSources).toContain('business_search')
    expect(getPrimitiveContract('ai_agent')?.canonicalSources).toContain('ai_agents')
    expect(getPrimitiveContract('ownership')?.canonicalSources).toContain('owner_id fields')
    expect(getPrimitiveContract('attachment')?.canonicalSources).toContain('file_attachments')
    expect(getPrimitiveContract('provenance')?.canonicalSources).toContain('business events')
  })
})
