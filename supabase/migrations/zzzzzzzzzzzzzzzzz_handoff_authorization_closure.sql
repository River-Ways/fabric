-- Close the handoff authorization gap (Phase E: cross-department handoffs).
--
-- `handoffs` (066, repaired in 080) carries a real lifecycle: from_staff_id,
-- to_staff_id, status (handed_off/accepted/declined/completed), deadline,
-- next_action, depends_on, evidence, accepted_at. But both of its policies only
-- test business membership:
--
--   handoffs_viewable  FOR SELECT USING (business_id IN (SELECT business_id FROM get_current_staff()))
--   handoffs_managing  FOR ALL    USING (business_id IN (SELECT business_id FROM get_current_staff()))
--
-- So every member of a business -- including a plain `staff` row -- can SELECT,
-- INSERT, UPDATE (including `status`) and DELETE every handoff in that business.
-- Measured pre-fix as a `staff` member: SELECT 1, UPDATE status 1, INSERT 1,
-- DELETE 1. A handoff is a directed commitment between two people, so mutating
-- someone else's is a separation-of-duties defect, not a convenience.
--
-- This migration replaces the membership-only policies with:
--   * read  = business membership (unchanged breadth);
--   * write = dispatch authority (owner/admin/manager/team_lead) OR the caller is
--             a participant in that specific row;
--   * delete = dispatch authority only (destructive).
--
-- It also guards the status lifecycle so a handoff cannot jump between arbitrary
-- states, and stamps accepted_at when a handoff is accepted.
--
-- Reuses the existing authoritative helpers (has_business_role, get_current_staff,
-- is_business_member) rather than introducing a second permission model.
--
-- Idempotent: DROP POLICY IF EXISTS / CREATE OR REPLACE / DROP TRIGGER IF EXISTS.

-- ---------- 1. one authoritative "may write this handoff" rule ----------
-- Dispatch roles may act on any handoff in their business; anyone else only on a
-- handoff they are the sender or receiver of. has_business_role() is TRUE for
-- server-side sessions (no JWT sub), so cron/automation/service_role keep working.
CREATE OR REPLACE FUNCTION public.can_manage_handoff(
  p_business_id  uuid,
  p_from_staff_id uuid,
  p_to_staff_id   uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
  SELECT public.has_business_role(
           p_business_id, ARRAY['owner', 'admin', 'manager', 'team_lead']
         )
      OR EXISTS (
           SELECT 1
           FROM public.get_current_staff() cs
           WHERE cs.business_id = p_business_id
             AND cs.id IN (p_from_staff_id, p_to_staff_id)
         );
$function$;

REVOKE ALL ON FUNCTION public.can_manage_handoff(uuid, uuid, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.can_manage_handoff(uuid, uuid, uuid) TO authenticated;

-- ---------- 2. replace the membership-only policies ----------
DROP POLICY IF EXISTS handoffs_viewable ON public.handoffs;
DROP POLICY IF EXISTS handoffs_managing ON public.handoffs;

-- Read: any member of the business (org-scope access included), as before.
CREATE POLICY handoffs_viewable ON public.handoffs
  FOR SELECT
  USING (public.is_business_member(business_id));

-- Create: dispatch roles, or the caller creating a handoff they send/receive.
-- The WITH CHECK on the NEW row stops a non-dispatcher from authoring a handoff
-- under someone else's name.
CREATE POLICY handoffs_insert ON public.handoffs
  FOR INSERT
  WITH CHECK (public.can_manage_handoff(business_id, from_staff_id, to_staff_id));

-- Update: dispatch roles, or a participant of this specific row. Re-checked on
-- the new row, so a non-dispatcher cannot reassign a handoff away from
-- themselves to keep editing it.
CREATE POLICY handoffs_update ON public.handoffs
  FOR UPDATE
  USING (public.can_manage_handoff(business_id, from_staff_id, to_staff_id))
  WITH CHECK (public.can_manage_handoff(business_id, from_staff_id, to_staff_id));

-- Delete: destructive, dispatch authority only.
CREATE POLICY handoffs_delete ON public.handoffs
  FOR DELETE
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin', 'manager', 'team_lead']));

-- ---------- 3. guard the status lifecycle ----------
-- Permitted transitions (handed_off -> accepted/declined/completed;
-- accepted -> completed/declined; declined -> handed_off for re-dispatch).
-- Acceptance stamps accepted_at so "delivered", "read" and "accepted" stay
-- distinct facts.
CREATE OR REPLACE FUNCTION public.guard_handoff_status_transition()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, auth, pg_temp
AS $fn$
DECLARE
  v_dispatch_authorized BOOLEAN;
BEGIN
  v_dispatch_authorized := public.has_business_role(
    OLD.business_id, ARRAY['owner', 'admin', 'manager', 'team_lead']
  );

  IF NOT v_dispatch_authorized THEN
    -- A participant may only perform lifecycle actions as the assigned recipient.
    IF NOT EXISTS (
      SELECT 1
      FROM public.get_current_staff() cs
      WHERE cs.business_id = OLD.business_id
        AND cs.id = OLD.to_staff_id
    ) THEN
      RAISE EXCEPTION 'Only the assigned recipient or a dispatch manager can change handoff state'
        USING ERRCODE = '42501';
    END IF;

    -- Participants cannot rewrite the commitment, reassign it, change its
    -- business, or replace its linked record. Only lifecycle fields are mutable.
    IF (to_jsonb(NEW) - ARRAY['status', 'accepted_at', 'decline_reason'])
       IS DISTINCT FROM
       (to_jsonb(OLD) - ARRAY['status', 'accepted_at', 'decline_reason']) THEN
      RAISE EXCEPTION 'Handoff participants cannot edit or reassign handoff details'
        USING ERRCODE = '42501';
    END IF;

    -- A decline reason is written once, with the decline transition. It cannot
    -- be rewritten after the sender has received the original decision.
    IF NEW.decline_reason IS DISTINCT FROM OLD.decline_reason
       AND NOT (OLD.status IN ('handed_off', 'accepted') AND NEW.status = 'declined') THEN
      RAISE EXCEPTION 'A decline reason can only be set when declining a handoff'
        USING ERRCODE = '42501';
    END IF;

    -- Only the server-side acceptance transition can stamp accepted_at.
    IF NEW.accepted_at IS DISTINCT FROM OLD.accepted_at
       AND NOT (OLD.status = 'handed_off' AND NEW.status = 'accepted') THEN
      RAISE EXCEPTION 'accepted_at is managed by the handoff lifecycle'
        USING ERRCODE = '42501';
    END IF;

    -- Re-dispatch after a decline is a manager action. The sender uses a new
    -- handoff for follow-up so the original decline remains immutable evidence.
    IF OLD.status = 'declined' AND NEW.status = 'handed_off' THEN
      RAISE EXCEPTION 'Create a new handoff to follow up on a declined handoff'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  IF NEW.status IS DISTINCT FROM OLD.status THEN
    IF NOT (
         (OLD.status = 'handed_off' AND NEW.status IN ('accepted', 'declined', 'completed'))
      OR (OLD.status = 'accepted'   AND NEW.status IN ('completed', 'declined'))
      OR (OLD.status = 'declined'   AND NEW.status = 'handed_off')
    ) THEN
      RAISE EXCEPTION 'invalid handoff status transition: % -> %', OLD.status, NEW.status;
    END IF;

    IF NEW.status = 'accepted' THEN
      NEW.accepted_at := COALESCE(OLD.accepted_at, now());
    END IF;
  END IF;
  RETURN NEW;
END;
$fn$;

REVOKE ALL ON FUNCTION public.guard_handoff_status_transition() FROM PUBLIC;

DROP TRIGGER IF EXISTS trg_handoff_status_transition ON public.handoffs;
CREATE TRIGGER trg_handoff_status_transition
  BEFORE UPDATE ON public.handoffs
  FOR EACH ROW EXECUTE FUNCTION public.guard_handoff_status_transition();

-- ---------- 4. verify ----------
DO $verify$
DECLARE
  v_n integer;
  v_def text;
BEGIN
  -- Exactly the four intended policies, and no membership-only ALL policy left.
  SELECT count(*) INTO v_n FROM pg_policies
   WHERE schemaname = 'public' AND tablename = 'handoffs';
  IF v_n <> 4 THEN
    RAISE EXCEPTION 'expected 4 handoff policies, found %', v_n;
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
     WHERE schemaname = 'public' AND tablename = 'handoffs'
       AND cmd = 'ALL' AND policyname = 'handoffs_managing'
  ) THEN
    RAISE EXCEPTION 'membership-only handoffs_managing policy still present';
  END IF;

  SELECT pg_get_functiondef('public.can_manage_handoff(uuid,uuid,uuid)'::regprocedure)
    INTO v_def;
  IF position('HAS_BUSINESS_ROLE' IN upper(v_def)) = 0 THEN
    RAISE EXCEPTION 'can_manage_handoff() does not gate on role';
  END IF;

  SELECT count(*) INTO v_n FROM pg_trigger
   WHERE tgrelid = 'public.handoffs'::regclass
     AND tgname = 'trg_handoff_status_transition'
     AND NOT tgisinternal;
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'handoff status transition guard is not installed';
  END IF;
END
$verify$;
