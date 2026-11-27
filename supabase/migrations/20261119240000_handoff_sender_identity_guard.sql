-- A non-dispatch member may create a handoff only as themselves.
-- The previous participant predicate also accepted the recipient, which let
-- a recipient forge another staff member as the sender.
DROP POLICY IF EXISTS handoffs_insert ON public.handoffs;

CREATE POLICY handoffs_insert ON public.handoffs
  FOR INSERT
  WITH CHECK (
    public.has_business_role(
      business_id, ARRAY['owner', 'admin', 'manager', 'team_lead']
    )
    OR EXISTS (
      SELECT 1
      FROM public.get_current_staff() cs
      WHERE cs.business_id = handoffs.business_id
        AND cs.id = handoffs.from_staff_id
    )
  );

DO $verify$
DECLARE
  v_policy text;
BEGIN
  SELECT with_check INTO v_policy
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'handoffs'
    AND policyname = 'handoffs_insert';

  IF v_policy IS NULL
     OR position('FROM_STAFF_ID' IN upper(v_policy)) = 0
     OR position('GET_CURRENT_STAFF' IN upper(v_policy)) = 0
     OR position('HAS_BUSINESS_ROLE' IN upper(v_policy)) = 0 THEN
    RAISE EXCEPTION 'handoff insert policy does not enforce sender identity';
  END IF;
END
$verify$;

COMMENT ON POLICY handoffs_insert ON public.handoffs IS
  'Dispatch roles may create for their business; other members may create only as the authenticated sender.';
