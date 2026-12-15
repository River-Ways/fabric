DO $test$
DECLARE
  v_constraint text;
  v_policy text;
BEGIN
  SELECT pg_get_constraintdef(oid) INTO v_constraint
  FROM pg_constraint
  WHERE conrelid = 'public.user_workspace_selections'::regclass
    AND conname = 'user_workspace_selections_user_business_key'
    AND contype = 'u';

  IF v_constraint IS DISTINCT FROM 'UNIQUE (user_id, business_id)' THEN
    RAISE EXCEPTION 'TEST FAIL: workspace selections are not unique per user and business';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.user_workspace_selections'::regclass
      AND contype = 'u'
      AND pg_get_constraintdef(oid) = 'UNIQUE (user_id)'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: obsolete user-only workspace selection uniqueness remains';
  END IF;

  SELECT qual || ' ' || with_check INTO v_policy
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'user_workspace_selections'
    AND policyname = 'user_workspace_selections_direct_business';

  IF v_policy IS NULL
     OR position('auth.uid()' IN lower(v_policy)) = 0
     OR position('business_id' IN lower(v_policy)) = 0
     OR position('coalesce' IN lower(v_policy)) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: workspace selection RLS is not tied to direct business membership';
  END IF;

  RAISE NOTICE 'PASS: workspace selection is per-business and RLS requires direct active membership';
END
$test$;
