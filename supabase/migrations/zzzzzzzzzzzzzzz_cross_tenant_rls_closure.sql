-- ============================================
-- Cross-tenant RLS closure: business-scoped tables left without RLS.
--
-- Root cause: 072_rls_backfill_cross_tenant_tables.sql guards each block with
-- `EXCEPTION WHEN undefined_table` and is named with a 0-prefixed numeric
-- prefix, so it applies BEFORE the timestamp-named migrations that create the
-- tables it targets (e.g. 20240101000001_automation_webhook_tables.sql creates
-- `recognition`). When the table did not exist yet the guarded block silently
-- skipped, and the table was later created with no RLS at all — leaving any
-- authenticated user able to read and write every business's rows.
--
-- Confirmed on the migrated schema: `recognition` (created after 072) and
-- `business_health_scores` (created by 093, never covered) both had
-- relrowsecurity = false while granting SELECT/INSERT/UPDATE/DELETE to
-- `authenticated`. This migration runs last (zz-prefixed) so both tables exist.
-- ============================================

-- 1. recognition — read from CompanyWall.tsx.
DO $$ BEGIN
  ALTER TABLE public.recognition ENABLE ROW LEVEL SECURITY;

  DROP POLICY IF EXISTS "recognition business read" ON public.recognition;
  CREATE POLICY "recognition business read"
    ON public.recognition FOR SELECT
    USING (business_id IN (SELECT business_id FROM get_current_staff()));

  DROP POLICY IF EXISTS "recognition business write" ON public.recognition;
  CREATE POLICY "recognition business write"
    ON public.recognition FOR ALL
    USING (business_id IN (SELECT business_id FROM get_current_staff()))
    WITH CHECK (business_id IN (SELECT business_id FROM get_current_staff()));
EXCEPTION WHEN undefined_table OR undefined_column THEN
  RAISE NOTICE 'recognition not found, skipping';
END $$;

-- 2. business_health_scores — written only by SECURITY DEFINER engine
-- functions, so it needs a business-scoped read policy and no client write
-- policy (least privilege; definer functions bypass RLS).
DO $$ BEGIN
  ALTER TABLE public.business_health_scores ENABLE ROW LEVEL SECURITY;

  DROP POLICY IF EXISTS "business_health_scores business read" ON public.business_health_scores;
  CREATE POLICY "business_health_scores business read"
    ON public.business_health_scores FOR SELECT
    USING (business_id IN (SELECT business_id FROM get_current_staff()));
EXCEPTION WHEN undefined_table OR undefined_column THEN
  RAISE NOTICE 'business_health_scores not found, skipping';
END $$;

-- 3. Invariant guard: no business-scoped table may exist without RLS. Fails
-- the migration loudly rather than silently leaving a cross-tenant hole.
DO $$
DECLARE
  v_offenders text;
BEGIN
  SELECT string_agg(c.relname, ', ' ORDER BY c.relname)
    INTO v_offenders
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND c.relkind = 'r'
    AND c.relrowsecurity = false
    AND EXISTS (
      SELECT 1 FROM information_schema.columns col
      WHERE col.table_schema = 'public'
        AND col.table_name = c.relname
        AND col.column_name = 'business_id'
    );
  IF v_offenders IS NOT NULL THEN
    RAISE EXCEPTION 'business-scoped tables without RLS: %', v_offenders;
  END IF;
END $$;
