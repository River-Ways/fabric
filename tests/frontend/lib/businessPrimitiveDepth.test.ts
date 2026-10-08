import { describe, expect, it } from 'vitest'
import { AVENIZE_SYSTEM_PRIMITIVES, AVENIZE_PRIMITIVE_CONTRACTS } from '../../../src/lib/businessPrimitiveRegistry'

describe('business object depth contract', () => {
  it('includes the cross-cutting ownership, attachment and provenance semantics', () => {
    expect(AVENIZE_SYSTEM_PRIMITIVES).toEqual(expect.arrayContaining([
      'ownership', 'attachment', 'provenance',
    ]))
  })

  it('keeps canonical contracts compositional rather than duplicating domain stores', () => {
    const ids = new Set(AVENIZE_PRIMITIVE_CONTRACTS.map(contract => contract.id))
    expect(ids.size).toBe(AVENIZE_PRIMITIVE_CONTRACTS.length)
    for (const contract of AVENIZE_PRIMITIVE_CONTRACTS) {
      expect(contract.canonicalSources.length).toBeGreaterThan(0)
      expect(contract.reusableAcross.length).toBeGreaterThan(0)
    }
  })
})
