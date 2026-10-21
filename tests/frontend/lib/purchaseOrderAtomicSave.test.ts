import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const migration = readFileSync('supabase/migrations/20261020213000_atomic_purchase_order_save.sql', 'utf8')
const source = readFileSync('src/pages/PurchaseOrders.tsx', 'utf8')

describe('atomic draft purchase-order save', () => {
  it('exposes a transaction-backed RPC and restricts it to authenticated callers', () => {
    expect(migration).toContain('CREATE OR REPLACE FUNCTION public.save_draft_purchase_order(')
    expect(migration).toContain('SECURITY DEFINER')
    expect(migration).toContain("REVOKE ALL ON FUNCTION public.save_draft_purchase_order(UUID, UUID, UUID, UUID, DATE, TEXT, JSONB) FROM PUBLIC, anon")
    expect(migration).toContain('GRANT EXECUTE ON FUNCTION public.save_draft_purchase_order(UUID, UUID, UUID, UUID, DATE, TEXT, JSONB) TO authenticated')
  })

  it('checks membership, vendor, draft status, line bounds, and product business scope', () => {
    expect(migration).toContain('s.user_id = auth.uid()')
    expect(migration).toContain('COALESCE(s.is_active, TRUE) = TRUE')
    expect(migration).toContain('COALESCE(s.active, TRUE) = TRUE')
    expect(migration).toContain('s.business_id = p_business_id')
    expect(migration).toContain('v.business_id = v_business_id')
    expect(migration).toContain("v_po_status IS DISTINCT FROM 'draft'")
    expect(migration).toContain('jsonb_array_length(p_lines) > 500')
    expect(migration).toContain('p.id = v_product_id AND p.business_id = v_business_id')
  })

  it('replaces the old lines and writes all new lines inside the same function transaction', () => {
    expect(migration).toContain('DELETE FROM public.purchase_order_items WHERE po_id = v_po_id')
    expect(migration).toContain('INSERT INTO public.purchase_order_items (')
    expect(migration).toContain('RETURN v_po_id')
  })

  it('uses the RPC instead of separate client header and line requests', () => {
    expect(source).toContain("supabase.rpc('save_draft_purchase_order'")
    expect(source).not.toContain("supabase.from('purchase_order_items').delete()")
    expect(source).not.toContain("supabase.from('purchase_order_items').insert(")
  })

  it('rejects invalid quantities and prices before submitting', () => {
    expect(source).toContain('!Number.isFinite(line.quantity) || line.quantity <= 0')
    expect(source).toContain('!Number.isFinite(line.unit_price) || line.unit_price < 0')
  })

  it('recalculates totals with qualified tenant-independent row identifiers', () => {
    expect(migration).toContain('WHERE item.po_id = v_target_po_id')
    expect(migration).toContain('WHERE po.id = v_target_po_id')
    expect(migration).toContain("TG_OP = 'UPDATE' AND OLD.po_id IS DISTINCT FROM NEW.po_id")
    expect(migration).toContain('WHERE item.po_id = OLD.po_id')
    // Check EXECUTABLE SQL, not the file text: the migration's header comment
    // quotes the very predicate being removed, so a raw not.toContain() would
    // fail on a correct migration.
    const executable = migration
      .split('\n')
      .map((line) => line.replace(/--.*$/, ''))
      .join('\n')
    expect(executable).not.toContain('WHERE po_id = po_id')
  })
})
