-- Workspace curation is per user AND business. The original user-only
-- uniqueness rule predates multi-business workspaces and causes a selection in
-- one subsidiary to overwrite the user's selection in another.
DO $constraint$
DECLARE
  v_constraint record;
BEGIN
  -- Different historical paths used the same one-column uniqueness rule with
  -- slightly different generated names. Remove every exact user-only key.
  FOR v_constraint IN
    SELECT conname
    FROM pg_constraint
    WHERE conrelid = 'public.user_workspace_selections'::regclass
      AND contype = 'u'
      AND pg_get_constraintdef(oid) = 'UNIQUE (user_id)'
  LOOP
    EXECUTE format('ALTER TABLE public.user_workspace_selections DROP CONSTRAINT %I', v_constraint.conname);
  END LOOP;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.user_workspace_selections'::regclass
      AND conname = 'user_workspace_selections_user_business_key'
      AND contype = 'u'
  ) THEN
    ALTER TABLE public.user_workspace_selections
      ADD CONSTRAINT user_workspace_selections_user_business_key
      UNIQUE (user_id, business_id);
  END IF;
END
$constraint$;

-- Personalization must not be written against a subsidiary the caller can only
-- see through organization scope. It requires exactly one direct active staff
-- identity in the row's own business; NULL legacy flags retain COALESCE(true).
DROP POLICY IF EXISTS user_workspace_selections_self_select
  ON public.user_workspace_selections;

CREATE POLICY user_workspace_selections_direct_business
  ON public.user_workspace_selections
  FOR ALL
  USING (
    user_id = auth.uid()
    AND (
      SELECT count(*) = 1
      FROM public.staff s
      WHERE s.user_id = auth.uid()
        AND s.business_id = user_workspace_selections.business_id
        AND COALESCE(s.active, true)
        AND COALESCE(s.is_active, true)
    )
  )
  WITH CHECK (
    user_id = auth.uid()
    AND (
      SELECT count(*) = 1
      FROM public.staff s
      WHERE s.user_id = auth.uid()
        AND s.business_id = user_workspace_selections.business_id
        AND COALESCE(s.active, true)
        AND COALESCE(s.is_active, true)
    )
  );

DO $verify$
DECLARE
  v_unique_count integer;
  v_policy text;
BEGIN
  SELECT count(*) INTO v_unique_count
  FROM pg_constraint
  WHERE conrelid = 'public.user_workspace_selections'::regclass
    AND contype = 'u'
    AND pg_get_constraintdef(oid) = 'UNIQUE (user_id, business_id)';

  SELECT qual || ' ' || with_check INTO v_policy
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'user_workspace_selections'
    AND policyname = 'user_workspace_selections_direct_business';

  IF v_unique_count <> 1
     OR EXISTS (
       SELECT 1 FROM pg_constraint
       WHERE conrelid = 'public.user_workspace_selections'::regclass
         AND contype = 'u'
         AND pg_get_constraintdef(oid) = 'UNIQUE (user_id)'
     )
     OR v_policy IS NULL
     OR position('auth.uid()' IN lower(v_policy)) = 0
     OR position('business_id' IN lower(v_policy)) = 0
     OR position('coalesce' IN lower(v_policy)) = 0 THEN
    RAISE EXCEPTION 'Workspace selection is not isolated by direct business membership';
  END IF;
END
$verify$;
