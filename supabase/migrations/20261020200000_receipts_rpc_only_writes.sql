-- Goods receipts must be created only through post_goods_receipt().
-- The earlier FOR ALL policies allowed authenticated clients to create empty
-- headers or append lines to an existing receipt outside the atomic RPC.
-- The SECURITY DEFINER RPC validates identity/business scope and owns the
-- header+line transaction; ordinary clients need read-only access here.

DROP POLICY IF EXISTS "gr_business_all" ON public.goods_receipts;
DROP POLICY IF EXISTS "goods_receipts_read" ON public.goods_receipts;
CREATE POLICY "goods_receipts_read"
  ON public.goods_receipts
  FOR SELECT
  USING (
    business_id = (SELECT business_id FROM public.get_current_staff())
  );

DROP POLICY IF EXISTS "grl_business_all" ON public.goods_receipt_lines;
DROP POLICY IF EXISTS "goods_receipt_lines_read" ON public.goods_receipt_lines;
CREATE POLICY "goods_receipt_lines_read"
  ON public.goods_receipt_lines
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1
        FROM public.goods_receipts AS gr
       WHERE gr.id = goods_receipt_lines.goods_receipt_id
         AND gr.business_id = (SELECT business_id FROM public.get_current_staff())
    )
  );

-- No INSERT/UPDATE/DELETE policies are defined for authenticated users.
-- The atomic SECURITY DEFINER RPC continues to insert both tables as owner.
-- Existing append-only triggers remain a second independent protection layer.
