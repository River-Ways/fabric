import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

// connected_records drops any neighbour whose title cannot be resolved
// (`WHERE x.title IS NOT NULL`). A record type missing from its title CASE is
// therefore not merely unlabelled — it is invisible, no matter how correct the
// edge in entity_relationships is. Documents were exactly that case: the edge
// existed and the row was filtered out, so a deal's contract could not be seen
// from the deal. These assertions keep every supported type resolvable.

const read = (p: string) => readFileSync(resolve(process.cwd(), p), 'utf8')

const rpcSql = read(
  'supabase/migrations/20261009150000_connected_records_readable_graph.sql')
const edgeSql = read(
  'supabase/migrations/20261009170000_document_generic_attachment_edge.sql')

describe('connected_records resolution contract', () => {
  it('resolves a title for every type the graph can contain', () => {
    // Each branch is what stops the type being silently dropped by the
    // `title IS NOT NULL` filter below the CASE.
    for (const t of ['customer', 'deal', 'invoice', 'payment', 'staff', 'task', 'project', 'document']) {
      expect(rpcSql, `missing title branch for ${t}`).toMatch(
        new RegExp(`WHEN '${t}' THEN`))
    }
  })

  it('resolves documents from the documents table, scoped to the business', () => {
    // Matching on the branch alone would pass on a lookup against the wrong
    // table. Assert the actual source and its tenant scope.
    expect(rpcSql).toMatch(
      /WHEN 'document' THEN \(SELECT d\.name FROM public\.documents d\s+WHERE d\.id = r\.entity_id AND d\.business_id = p_business_id\)/)
  })

  it('drops unresolvable rows rather than showing a bare id', () => {
    // This filter is why a missing CASE branch is an invisibility bug.
    expect(rpcSql).toMatch(/WHERE x\.title IS NOT NULL AND btrim\(x\.title\) <> ''/)
  })

  it('remains membership-guarded and non-mutating', () => {
    expect(rpcSql).toMatch(/get_current_staff\(\)/)
    expect(rpcSql).toMatch(/SECURITY DEFINER/)
    expect(rpcSql).not.toMatch(/\b(INSERT|UPDATE|DELETE)\b/)
  })
})

describe('document edge contract', () => {
  it('links the entity to the document, not the document to the entity', () => {
    // Forward-only traversal: the source is the record you open.
    expect(edgeSql).toMatch(
      /link_entities\(\s*v_business,\s*btrim\(lower\(p_entity_type\)\),\s*p_entity_id,\s*'has_document',\s*'document',\s*p_document_id/s)
    expect(edgeSql).not.toMatch(
      /link_entities\(\s*v_business,\s*'document',\s*p_document_id/s)
  })
})
