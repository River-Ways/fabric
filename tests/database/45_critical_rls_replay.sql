-- Reapply the critical RLS policy migration twice and prove the final policy set
-- remains singular and tenant-scoped. Executed after the full migration chain.

\ir ../../supabase/migrations/074_critical_rls_fix.sql
\ir ../../supabase/migrations/074_critical_rls_fix.sql

DO $assert$
DECLARE
  v_count integer;
  v_broad integer;
BEGIN
  SELECT count(*) INTO v_count
  FROM pg_policies
  WHERE schemaname = 'public'
    AND policyname IN (
      'businesses_own_select', 'businesses_own_update',
      'staff_business_select', 'staff_self_update', 'staff_admin_manage',
      'branding_business_select', 'branding_business_update', 'branding_business_insert',
      'user_xp_own_select', 'user_xp_own_insert', 'user_xp_own_update', 'user_xp_own_delete'
    );

  IF v_count <> 12 THEN
    RAISE EXCEPTION 'TEST FAIL: expected 12 canonical RLS policies after replay, found %', v_count;
  END IF;

  SELECT count(*) INTO v_broad
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename IN ('businesses', 'staff', 'business_branding', 'user_xp')
    AND (
      COALESCE(qual, '') = 'true'
      OR COALESCE(with_check, '') = 'true'
      OR policyname ILIKE '%allow all%'
    );

  IF v_broad <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: % broad permissive policy/policies remain on critical tenant tables', v_broad;
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('businesses', 'staff', 'business_branding', 'user_xp')
      AND policyname IN (
        'businesses_own_select', 'businesses_own_update',
        'staff_business_select', 'staff_self_update', 'staff_admin_manage',
        'branding_business_select', 'branding_business_update', 'branding_business_insert',
        'user_xp_own_select', 'user_xp_own_insert', 'user_xp_own_update', 'user_xp_own_delete'
      )
      AND permissive <> 'PERMISSIVE'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: canonical policy unexpectedly became restrictive';
  END IF;

  RAISE NOTICE 'PASS: critical RLS migration reapplies twice without duplicate or broad policies';
END
$assert$;
