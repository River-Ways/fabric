import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const triggerMigration = readFileSync(
  'supabase/migrations/20261020183000_harden_goods_receipt_integrity.sql',
  'utf8',
)
const rpcMigration = readFileSync(
  'supabase/migrations/20261020190000_atomic_goods_receipt_rpc.sql',
  'utf8',
)
const accessMigration = readFileSync(
  'supabase/migrations/20261020200000_receipts_rpc_only_writes.sql',
  'utf8',
)

describe('goods receipt integrity contract', () => {
  it('validates receipt, PO and line ownership and rejects closed orders at the trigger boundary', () => {
    expect(triggerMigration).toContain('v_receipt_business IS DISTINCT FROM v_po_business')
    expect(triggerMigration).toContain('v_receipt_po IS DISTINCT FROM v_item_po')
    expect(triggerMigration).toContain("v_po_status IN ('closed', 'cancelled')")
    expect(triggerMigration).toContain('FOR UPDATE OF gr, po, item')
  })

  it('keeps product balance and stock movement ledger in the same trigger transaction', () => {
    expect(triggerMigration).toContain('UPDATE public.products AS product')
    expect(triggerMigration).toContain('INSERT INTO public.stock_movements')
    expect(triggerMigration).toContain('NEW.quantity_received::INTEGER')
    expect(triggerMigration).toContain('Fractional product receipts are not supported')
  })

  it('makes receipt headers and lines append-only until a reversal workflow exists', () => {
    expect(triggerMigration).toContain('BEFORE UPDATE OR DELETE ON public.goods_receipt_lines')
    expect(triggerMigration).toContain('BEFORE UPDATE OR DELETE ON public.goods_receipts')
    expect(triggerMigration).toContain('Goods receipt history is immutable')
    expect(triggerMigration).toContain("TG_TABLE_NAME = 'goods_receipts' AND TG_OP = 'UPDATE'")
    expect(triggerMigration).toContain("(to_jsonb(NEW) - 'received_by') = (to_jsonb(OLD) - 'received_by')")
  })

  it('validates JSON array type before calling jsonb_array_length', () => {
    const typeGuard = rpcMigration.indexOf("jsonb_typeof(p_lines) IS DISTINCT FROM 'array'")
    const lengthCheck = rpcMigration.indexOf('jsonb_array_length(p_lines) = 0')
    expect(typeGuard).toBeGreaterThanOrEqual(0)
    expect(lengthCheck).toBeGreaterThan(typeGuard)
  })

  it('derives business scope from the authenticated staff member and limits receipt payloads', () => {
    expect(rpcMigration).toContain('s.user_id = auth.uid()')
    expect(rpcMigration).toContain('COALESCE(s.is_active, TRUE) = TRUE')
    expect(rpcMigration).toContain('COALESCE(s.active, TRUE) = TRUE')
    expect(rpcMigration).toContain('jsonb_array_length(p_lines) > 500')
    expect(rpcMigration).toContain('A purchase-order line may appear only once per receipt')
    expect(rpcMigration).toContain('GRANT EXECUTE ON FUNCTION public.post_goods_receipt')
  })

  it('removes direct client write policies so receipt headers and lines only change through the atomic RPC', () => {
    expect(accessMigration).toContain('DROP POLICY IF EXISTS "gr_business_all" ON public.goods_receipts')
    expect(accessMigration).toContain('FOR SELECT')
    expect(accessMigration).toContain('DROP POLICY IF EXISTS "grl_business_all" ON public.goods_receipt_lines')
    expect(accessMigration).toContain('No INSERT/UPDATE/DELETE policies are defined for authenticated users')
    // Check EXECUTABLE SQL: the migration's own header comment explains which
    // FOR ALL policies it removed, so a raw not.toContain() fails on a correct
    // migration. Every real policy must be FOR SELECT only.
    const accessSql = accessMigration
      .split('\n')
      .map((line) => line.replace(/--.*$/, ''))
      .join('\n')
    expect(accessSql).not.toContain('FOR ALL')
    expect(accessSql.match(/FOR SELECT/g)?.length).toBe(2)
  })
})
