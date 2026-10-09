import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'

/**
 * Gap 2 of the Huly deep-source benchmark (P1): documents had no generic
 * attachment edge, so a document could not point at the deal, project, invoice
 * or employee it belongs to. Modules worked around it with four ad-hoc tables
 * (staff_documents, ticket_attachments, file_attachments, capture_attachments),
 * which is exactly the §16 "a primitive should not be ad-hoc fields in unrelated
 * modules" problem — and the §7 "one connected system vs separate apps under one
 * shell" question.
 *
 * These lock the migration contract statically (the behavioural proof runs
 * against real Postgres in the PR evidence), so a future edit cannot quietly
 * drop the guard, the normalization, or the graph wiring.
 */

const MIGRATION = 'supabase/migrations/20261009170000_document_generic_attachment_edge.sql'
const sql = readFileSync(MIGRATION, 'utf8')

describe('document generic attachment edge (Gap 2)', () => {
  it('adds the edge additively, so existing documents keep working', () => {
    expect(sql).toMatch(/ADD COLUMN IF NOT EXISTS entity_type TEXT/i)
    expect(sql).toMatch(/ADD COLUMN IF NOT EXISTS entity_id UUID/i)
    // Additive only — no rewrite or destructive change to the documents table.
    expect(sql).not.toMatch(/DROP COLUMN/i)
    expect(sql).not.toMatch(/DELETE FROM public\.documents/i)
  })

  it('indexes the edge for lookups by target', () => {
    expect(sql).toMatch(/CREATE INDEX IF NOT EXISTS idx_documents_entity/i)
  })

  it('guards link_document on the caller business, failing explicitly (42501)', () => {
    // Membership is resolved server-side, never trusted from the client.
    expect(sql).toMatch(/FROM public\.get_current_staff\(\)/i)
    expect(sql).toMatch(/ERRCODE = '42501'/)
    // The document must belong to the caller's business.
    expect(sql).toMatch(/d\.business_id = v_business/i)
  })

  it('normalizes entity_type rather than storing arbitrary text', () => {
    expect(sql).toMatch(/btrim\(lower\(p_entity_type\)\)/)
  })

  it('rejects missing input instead of silently storing a broken edge', () => {
    expect(sql).toMatch(/entity_type is required/i)
    expect(sql).toMatch(/entity_id is required/i)
  })

  it('records the edge on the relationship graph, so documents are traversable', () => {
    // The whole point: the document stops being an island reachable by nothing.
    expect(sql).toMatch(/link_entities\(/)
    expect(sql).toMatch(/'document'/)
    expect(sql).toMatch(/'has_document'/)
    // Best-effort: a graph failure must never lose the attachment itself.
    expect(sql).toMatch(/EXCEPTION WHEN others THEN NULL/)
  })

  it('writes the edge entity -> document, the direction traversal actually follows', () => {
    // Direction is the difference between a working feature and a dead one.
    // recursive_neighbors walks FORWARD ONLY and every other edge in the graph
    // points from the record you open to the record it reveals (deal -> customer,
    // deal -> invoice). Writing document -> deal leaves the document reachable
    // only from the document, so opening the deal never shows its contract.
    // A test that only checked "some edge exists" or "the string 'document'
    // appears" passed while that was broken — assert the argument order.
    const call = sql.match(
      /link_entities\(\s*v_business,\s*btrim\(lower\(p_entity_type\)\),\s*p_entity_id,\s*'has_document',\s*'document',\s*p_document_id/s)
    expect(call).not.toBeNull()
    // And the reversed form must not be present anywhere.
    expect(sql).not.toMatch(
      /link_entities\(\s*v_business,\s*'document',\s*p_document_id/s)
  })

  it('guards the GRANT so the file does not abort on a bare Postgres', () => {
    // CI's migration-test image has no `authenticated` role; an unguarded GRANT
    // aborts the whole file even though the functions were created.
    expect(sql).toMatch(/pg_roles WHERE rolname = 'authenticated'/)
  })

  it('provides an unlink that detaches without deleting the document', () => {
    expect(sql).toMatch(/CREATE OR REPLACE FUNCTION public\.unlink_document/i)
    expect(sql).toMatch(/entity_type = NULL, entity_id = NULL/i)
  })

  it('does not touch the four workaround tables in this change', () => {
    // Migrating their data is a separate reviewed change with its own backfill.
    for (const t of ['staff_documents', 'ticket_attachments', 'file_attachments', 'capture_attachments']) {
      expect(sql).not.toMatch(new RegExp(`(ALTER|DROP) TABLE[^;]*${t}`, 'i'))
    }
  })
})
