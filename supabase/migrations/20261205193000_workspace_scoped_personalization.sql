-- Personal workspace preferences belong to a user + business membership.
-- A person may belong to multiple businesses; their chosen tool stack must not
-- leak across those workspaces or overwrite another membership's preferences.
BEGIN;

ALTER TABLE public.user_workspace_selections
  DROP CONSTRAINT IF EXISTS user_workspace_selections_user_key;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.user_workspace_selections'::regclass
      AND conname = 'user_workspace_selections_user_business_key'
  ) THEN
    ALTER TABLE public.user_workspace_selections
      ADD CONSTRAINT user_workspace_selections_user_business_key
      UNIQUE (user_id, business_id);
  END IF;
END;
$$;

-- Retain tenant isolation even though this is personal presentation state.
-- The caller must be a current member of the business on the row.
DROP POLICY IF EXISTS user_workspace_selections_self_select
  ON public.user_workspace_selections;
CREATE POLICY user_workspace_selections_self_select
  ON public.user_workspace_selections
  FOR ALL TO authenticated
  USING (
    user_id = auth.uid()
    AND EXISTS (
      SELECT 1
      FROM public.get_current_staff() AS current_staff
      WHERE current_staff.business_id = user_workspace_selections.business_id
    )
  )
  WITH CHECK (
    user_id = auth.uid()
    AND EXISTS (
      SELECT 1
      FROM public.get_current_staff() AS current_staff
      WHERE current_staff.business_id = user_workspace_selections.business_id
    )
  );

COMMENT ON CONSTRAINT user_workspace_selections_user_business_key
  ON public.user_workspace_selections IS
  'One personal tool-selection record per user and business membership.';

COMMIT;
