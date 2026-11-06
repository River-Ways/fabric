import { readFileSync, readdirSync } from 'node:fs'
import { join } from 'node:path'
import { describe, expect, it } from 'vitest'

/**
 * Regression guard for the injected tenant assertion.
 *
 * The tenant closure injects `PERFORM public.assert_business_access(...)` into
 * every authenticated-callable SECURITY DEFINER function that accepts
 * p_business_id. assert_business_access raises on NULL. That combination broke
 * every function whose own contract allows the caller to omit the business id
 * (`p_business_id uuid DEFAULT NULL`), including log_security_event, which is
 * called before a session exists and therefore can never pass one.
 *
 * These are source-level assertions. The runtime proof that the functions
 * actually work lives in tests/database/14_operational_business_graph_e2e.sql
 * and tests/database/16_cross_module_journeys.sql, which failed on this defect
 * and now pass.
 */
const MIGRATIONS_DIR = join(process.cwd(), 'supabase', 'migrations')

function closureSource(): string {
  const files = readdirSync(MIGRATIONS_DIR).filter((f) =>
    f.includes('assert_null_scope_and_link_entities_guard_closure'),
  )
  expect(files.length).toBe(1)
  return readFileSync(join(MIGRATIONS_DIR, files[0]), 'utf8')
}

describe('injected tenant assertion is null-scoped', () => {
  it('leaves the helper refusing NULL, as suite 32 requires', () => {
    // The helper's own contract must NOT be relaxed: making it a no-op for NULL
    // would trade one failing suite for another and weaken a security control.
    // This migration therefore does not redefine the helper at all; it only
    // verifies the helper still refuses NULL.
    const src = closureSource()
    expect(src).not.toMatch(/CREATE OR REPLACE FUNCTION public\.assert_business_access/)
    expect(src).toContain('p_business_id IS NULL')
    expect(src).toContain('no longer refuses NULL')
  })

  it('wraps the injected call in a NULL guard rather than removing it', () => {
    const src = closureSource()
    // The wrapper is applied generically so it cannot drift from the injected
    // shape, and the injected call itself is preserved for non-NULL callers.
    expect(src).toContain('IF p_business_id IS NOT NULL THEN')
    expect(src).toContain('PERFORM public.assert_business_access(p_business_id);')
    expect(src).toContain('p_business_id uuid DEFAULT NULL')
  })

  it('restores link_entities with a graceful (returning) denial, not a raising one', () => {
    const src = closureSource()
    const start = src.indexOf('CREATE OR REPLACE FUNCTION public.link_entities')
    // Slice only the function body: the trailing verification block legitimately
    // mentions assert_business_access to prove it is absent from the body.
    const end = src.indexOf('$fn$;', start)
    const linkBlock = src.slice(start, end)
    // The event bus treats this writer as best-effort, so a non-member is denied
    // by returning; the injected assertion would have raised instead.
    expect(linkBlock).toContain('RETURN;')
    expect(linkBlock).toContain('get_current_staff()')
    expect(linkBlock).not.toContain('assert_business_access')
  })

  it('keeps the revoke that stops unauthenticated callers reaching link_entities', () => {
    const src = closureSource()
    expect(src).toMatch(/REVOKE ALL ON FUNCTION public\.link_entities[\s\S]*FROM public, anon/)
  })

  it('sorts after every other migration so re-injection cannot win', () => {
    const files = readdirSync(MIGRATIONS_DIR).sort()
    const mine = files.find((f) => f.includes('assert_null_scope'))
    expect(mine).toBeDefined()
    // Every other z-prefixed closure carries 25 leading z characters or fewer.
    const zCount = (mine as string).match(/^z+/)?.[0].length ?? 0
    expect(zCount).toBe(26)
    const later = files.filter(
      (f) => f > (mine as string) && !f.includes('assert_null_scope'),
    )
    expect(later).toEqual([])
  })
})
