import { describe, expect, it } from 'vitest'
import { AVENIZE_SYSTEM_PRIMITIVES } from '../../../src/lib/businessPrimitiveRegistry'

describe('business primitive depth contract', () => {
  it('includes ownership, attachment and provenance semantics', () => {
    expect(AVENIZE_SYSTEM_PRIMITIVES).toEqual(expect.arrayContaining(['ownership', 'attachment', 'provenance']))
  })

})
