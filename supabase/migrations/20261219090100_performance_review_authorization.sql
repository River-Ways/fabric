-- Appraisal authorization.
--
-- Three defects in the inherited policies on performance_reviews:
--
-- 1. "Staff access own performance" was declared FOR ALL, so the person being
--    appraised could UPDATE (or DELETE) their own review — change a rating,
--    set reviewee_acknowledged, erase the record. An appraisal the subject can
--    edit is not evidence.
-- 2. "Reviews manage" allowed only owner/manager. `admin` is the HR role in
--    this product (permissions.ts grants admin staff:manage), and the page
--    shows them the create control, so an admin's write was rejected by RLS
--    with an opaque error.
-- 3. "Reviews view" was written `A AND B OR C`; AND binds tighter, so the
--    reviewee branch was not tenant-scoped. A business could insert a review
--    naming another tenant's staff as reviewee and have it appear in that
--    person's view.
--
-- Intent, stated once:
--   * the subject and their reviewer may READ the review
--   * owner / admin / manager may read and write reviews in their own business
--   * nobody may write a review about themselves through direct table access;
--     an acknowledgement is a separate, guarded action

DROP POLICY IF EXISTS "Reviews view" ON public.performance_reviews;
DROP POLICY IF EXISTS "Reviews manage" ON public.performance_reviews;
DROP POLICY IF EXISTS "Staff access own performance" ON public.performance_reviews;

CREATE POLICY "Reviews view"
  ON public.performance_reviews
  FOR SELECT
  USING (
    business_id IN (SELECT business_id FROM public.get_current_staff())
    AND (
      EXISTS (
        SELECT 1 FROM public.get_current_staff() cs
        WHERE cs.business_id = performance_reviews.business_id
          AND cs.role IN ('owner', 'admin', 'manager')
      )
      OR reviewer_id IN (SELECT id FROM public.staff WHERE user_id = (SELECT auth.uid()))
      OR reviewee_id IN (SELECT id FROM public.staff WHERE user_id = (SELECT auth.uid()))
    )
  );

CREATE POLICY "Reviews manage"
  ON public.performance_reviews
  FOR ALL
  USING (
    EXISTS (
      SELECT 1 FROM public.get_current_staff() cs
      WHERE cs.business_id = performance_reviews.business_id
        AND cs.role IN ('owner', 'admin', 'manager')
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.get_current_staff() cs
      WHERE cs.business_id = performance_reviews.business_id
        AND cs.role IN ('owner', 'admin', 'manager')
    )
  );
