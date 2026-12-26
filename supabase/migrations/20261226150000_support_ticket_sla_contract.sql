-- Support ticket SLA contract: use the existing per-business sla_policies table.
-- No global or invented SLA targets are inserted. Tickets without a matching
-- configured policy remain explicitly "No SLA configured".

ALTER TABLE public.tickets
  ADD COLUMN IF NOT EXISTS sla_policy_id UUID REFERENCES public.sla_policies(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS first_response_due_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS resolution_due_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS escalation_due_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS escalation_to UUID REFERENCES public.staff(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS escalated_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS resolved_by UUID REFERENCES public.staff(id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS idx_tickets_sla_open_due
  ON public.tickets (business_id, resolution_due_at)
  WHERE status NOT IN ('resolved','closed');

CREATE OR REPLACE FUNCTION public.apply_ticket_sla_policy()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_policy public.sla_policies%ROWTYPE;
  v_created_at TIMESTAMPTZ;
BEGIN
  IF TG_OP = 'UPDATE' THEN
    IF NEW.business_id IS NOT DISTINCT FROM OLD.business_id
       AND NEW.category IS NOT DISTINCT FROM OLD.category
       AND NEW.priority IS NOT DISTINCT FROM OLD.priority
       AND NEW.sla_policy_id IS NOT DISTINCT FROM OLD.sla_policy_id THEN
      -- Due dates are policy-derived snapshots, not client-editable fields.
      -- Preserve them on ordinary ticket updates even if the policy is later
      -- deactivated; only a policy/priority/business reclassification recalculates.
      NEW.first_response_due_at := OLD.first_response_due_at;
      NEW.resolution_due_at := OLD.resolution_due_at;
      NEW.escalation_due_at := OLD.escalation_due_at;
      NEW.escalation_to := OLD.escalation_to;
      IF OLD.escalated_at IS NOT NULL THEN
        NEW.escalated_at := OLD.escalated_at;
      END IF;
      RETURN NEW;
    END IF;
  END IF;

  IF NEW.sla_policy_id IS NULL THEN
    -- Apply the most specific active policy for every ticket creation path,
    -- including tickets raised by internal workflows rather than the UI.
    SELECT p.id INTO NEW.sla_policy_id
    FROM public.sla_policies p
    WHERE p.business_id = NEW.business_id
      AND COALESCE(p.is_active, true) = true
      AND (p.issue_type IS NULL OR p.issue_type IN ('ticket', NEW.category))
      AND (p.priority IS NULL OR p.priority = NEW.priority)
    ORDER BY
      CASE WHEN p.issue_type = NEW.category THEN 0 WHEN p.issue_type = 'ticket' THEN 1 ELSE 2 END,
      CASE WHEN p.priority = NEW.priority THEN 0 ELSE 1 END,
      p.id
    LIMIT 1;
  END IF;

  IF NEW.sla_policy_id IS NULL THEN
    NEW.first_response_due_at := NULL;
    NEW.resolution_due_at := NULL;
    NEW.escalation_due_at := NULL;
    NEW.escalation_to := NULL;
    RETURN NEW;
  END IF;

  SELECT * INTO v_policy
  FROM public.sla_policies p
  WHERE p.id = NEW.sla_policy_id
    AND p.business_id = NEW.business_id
    AND COALESCE(p.is_active, true) = true
    AND (p.issue_type IS NULL OR p.issue_type IN ('ticket', NEW.category))
    AND (p.priority IS NULL OR p.priority = NEW.priority)
  LIMIT 1;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SLA policy is inactive, mismatched or outside this business'
      USING ERRCODE = '42501';
  END IF;

  IF v_policy.escalation_to IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.id = v_policy.escalation_to
      AND s.business_id = NEW.business_id
      AND COALESCE(s.is_active, s.active, true) = true
  ) THEN
    RAISE EXCEPTION 'SLA escalation target must be an active staff member of this business'
      USING ERRCODE = '23514';
  END IF;

  IF TG_OP = 'INSERT' AND current_user <> 'postgres' THEN
    v_created_at := now();
  ELSE
    v_created_at := COALESCE(NEW.created_at, now());
  END IF;
  NEW.first_response_due_at := CASE
    WHEN v_policy.response_time_hours IS NULL THEN NULL
    ELSE v_created_at + make_interval(hours => v_policy.response_time_hours)
  END;
  NEW.resolution_due_at := CASE
    WHEN v_policy.resolution_time_hours IS NULL THEN NULL
    ELSE v_created_at + make_interval(hours => v_policy.resolution_time_hours)
  END;
  NEW.escalation_to := v_policy.escalation_to;
  NEW.escalation_due_at := CASE
    WHEN v_policy.escalation_hours IS NULL OR v_policy.escalation_to IS NULL THEN NULL
    ELSE v_created_at + make_interval(hours => v_policy.escalation_hours)
  END;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS apply_ticket_sla_policy_trg ON public.tickets;
CREATE TRIGGER apply_ticket_sla_policy_trg
  BEFORE INSERT OR UPDATE
  ON public.tickets
  FOR EACH ROW
  EXECUTE FUNCTION public.apply_ticket_sla_policy();

-- Internal notes do not satisfy first-response commitments. Only a
-- customer-visible staff reply starts/stops the first-response clock.
CREATE OR REPLACE FUNCTION public.set_first_response()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $function$
BEGIN
  IF NEW.first_response_at IS NULL THEN
    SELECT MIN(r.created_at) INTO NEW.first_response_at
    FROM public.ticket_replies r
    WHERE r.ticket_id = NEW.id
      AND r.sender_type = 'staff'
      AND COALESCE(r.is_internal, false) = false;
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.capture_ticket_first_response()
RETURNS TRIGGER
AS $function$
DECLARE
  v_business_id UUID;
BEGIN
  IF NEW.sender_type = 'staff' AND COALESCE(NEW.is_internal, false) = false THEN
    SELECT t.business_id INTO v_business_id
    FROM public.tickets t
    WHERE t.id = NEW.ticket_id;

    IF auth.uid() IS NULL OR NOT EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.user_id = auth.uid()
        AND s.business_id = v_business_id
        AND COALESCE(s.is_active, s.active, true) = true
    ) THEN
      RAISE EXCEPTION 'First response must be recorded by an active member of the ticket business'
        USING ERRCODE = '42501';
    END IF;

    UPDATE public.tickets
    SET first_response_at = COALESCE(first_response_at, now())
    WHERE id = NEW.ticket_id
      AND first_response_at IS NULL;
  END IF;
  RETURN NEW;
END;
$function$
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp;

DROP TRIGGER IF EXISTS capture_ticket_first_response_trg ON public.ticket_replies;
CREATE TRIGGER capture_ticket_first_response_trg
  AFTER INSERT ON public.ticket_replies
  FOR EACH ROW
  EXECUTE FUNCTION public.capture_ticket_first_response();

REVOKE ALL ON FUNCTION public.capture_ticket_first_response() FROM PUBLIC, anon, authenticated;

-- The canonical reply trigger now owns first-response recording. Retire the
-- legacy ticket-update trigger so clients cannot synthesize a response time.
DROP TRIGGER IF EXISTS on_ticket_update_first_response ON public.tickets;

COMMENT ON COLUMN public.tickets.sla_policy_id IS
  'Business-owned SLA policy applied when the ticket was created or explicitly reclassified.';
COMMENT ON COLUMN public.tickets.first_response_due_at IS
  'Calendar-time response target derived from the selected business SLA policy; NULL means no target configured.';
COMMENT ON COLUMN public.tickets.resolution_due_at IS
  'Calendar-time resolution target derived from the selected business SLA policy; NULL means no target configured.';
COMMENT ON COLUMN public.tickets.escalation_due_at IS
  'Calendar-time escalation threshold derived from the selected business SLA policy; no automatic escalation is implied.';
COMMENT ON COLUMN public.tickets.escalated_at IS
  'Timestamp of a staff-recorded manual escalation to the configured escalation owner.';


-- Escalation is an explicit, authorized staff action once the configured
-- calendar-time threshold is reached. It is not silently auto-escalated.
CREATE OR REPLACE FUNCTION public.validate_ticket_sla_escalation()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_actor public.staff%ROWTYPE;
BEGIN
  IF NEW.escalated_at IS NOT NULL AND OLD.escalated_at IS NULL THEN
    IF NEW.status IN ('resolved','closed')
       OR NEW.escalation_due_at IS NULL OR now() < NEW.escalation_due_at
       OR NEW.escalation_to IS NULL
       OR NEW.assignee_id IS DISTINCT FROM NEW.escalation_to
       OR NOT EXISTS (
         SELECT 1 FROM public.staff target
         WHERE target.id = NEW.escalation_to
           AND target.business_id = NEW.business_id
           AND COALESCE(target.is_active, target.active, true) = true
       ) THEN
      RAISE EXCEPTION 'Ticket is not eligible for this SLA escalation'
        USING ERRCODE = '23514';
    END IF;

    SELECT * INTO v_actor
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = NEW.business_id
      AND COALESCE(s.is_active, s.active, true) = true
    LIMIT 1;

    IF v_actor.id IS NULL OR v_actor.role NOT IN ('owner','admin','manager') THEN
      RAISE EXCEPTION 'Only an active owner, admin or manager may escalate this ticket'
        USING ERRCODE = '42501';
    END IF;

    NEW.escalated_at := now();
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS validate_ticket_sla_escalation_trg ON public.tickets;
CREATE TRIGGER validate_ticket_sla_escalation_trg
  BEFORE UPDATE ON public.tickets
  FOR EACH ROW
  EXECUTE FUNCTION public.validate_ticket_sla_escalation();

CREATE OR REPLACE FUNCTION public.log_ticket_sla_escalation()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_actor_id UUID;
BEGIN
  IF NEW.escalated_at IS NOT NULL AND OLD.escalated_at IS NULL THEN
    SELECT s.id INTO v_actor_id
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = NEW.business_id
      AND COALESCE(s.is_active, s.active, true) = true
    LIMIT 1;

    INSERT INTO public.ticket_activity (ticket_id, staff_id, action, details)
    VALUES (
      NEW.id,
      v_actor_id,
      'sla_escalated',
      jsonb_build_object(
        'escalated_to', NEW.assignee_id,
        'escalation_due_at', NEW.escalation_due_at,
        'escalated_at', NEW.escalated_at
      )
    );
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS log_ticket_sla_escalation_trg ON public.tickets;
CREATE TRIGGER log_ticket_sla_escalation_trg
  AFTER UPDATE ON public.tickets
  FOR EACH ROW
  EXECUTE FUNCTION public.log_ticket_sla_escalation();


-- SLA commitments are business policy. All members can read the configured
-- targets; only owners and admins can create or change them.
DROP POLICY IF EXISTS "Staff access sla_policies" ON public.sla_policies;
DROP POLICY IF EXISTS sla_policies_tenant_read ON public.sla_policies;
DROP POLICY IF EXISTS sla_policies_owner_manage ON public.sla_policies;

CREATE POLICY sla_policies_tenant_read
  ON public.sla_policies FOR SELECT
  USING (business_id IN (SELECT business_id FROM public.get_current_staff()));

CREATE POLICY sla_policies_owner_manage
  ON public.sla_policies FOR ALL
  USING (
    EXISTS (
      SELECT 1 FROM public.get_current_staff() cs
      WHERE cs.business_id = sla_policies.business_id
        AND cs.role IN ('owner','admin')
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.get_current_staff() cs
      WHERE cs.business_id = sla_policies.business_id
        AND cs.role IN ('owner','admin')
    )
  );


-- Authenticated staff cannot forge customer replies or attribute staff replies
-- to another teammate. Service-role portal workflows may still create customer
-- messages through their separately controlled server path.
CREATE OR REPLACE FUNCTION public.enforce_ticket_reply_actor()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_business_id UUID;
  v_actor public.staff%ROWTYPE;
BEGIN
  IF auth.uid() IS NOT NULL THEN
    SELECT t.business_id INTO v_business_id
    FROM public.tickets t
    WHERE t.id = NEW.ticket_id;

    IF v_business_id IS NULL THEN
      RAISE EXCEPTION 'Ticket not found or not accessible'
        USING ERRCODE = '42501';
    END IF;

    SELECT * INTO v_actor
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = v_business_id
      AND COALESCE(s.is_active, s.active, true) = true
    LIMIT 1;

    IF v_actor.id IS NULL
       OR NEW.sender_type IS DISTINCT FROM 'staff'
       OR NEW.sender_id IS DISTINCT FROM v_actor.id THEN
      RAISE EXCEPTION 'Authenticated ticket replies must be attributed to the current business staff member'
        USING ERRCODE = '42501';
    END IF;

    NEW.sender_name := v_actor.name;
    NEW.created_at := now();
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS enforce_ticket_reply_actor_trg ON public.ticket_replies;
CREATE TRIGGER enforce_ticket_reply_actor_trg
  BEFORE INSERT ON public.ticket_replies
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_ticket_reply_actor();

REVOKE INSERT ON public.ticket_replies FROM PUBLIC, anon;
GRANT INSERT ON public.ticket_replies TO authenticated;


-- first_response_at and resolved_at are server-owned SLA timestamps. Clients
-- may change ticket status, but cannot backdate, erase or fabricate these clocks.
CREATE OR REPLACE FUNCTION public.guard_ticket_sla_timestamps()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_actor public.staff%ROWTYPE;
BEGIN
  IF TG_OP = 'INSERT' THEN
    -- New tickets cannot arrive with fabricated historical SLA timestamps.
    NEW.first_response_at := NULL;
    NEW.escalated_at := NULL;
    IF current_user <> 'postgres' THEN
      NEW.created_at := now();
    END IF;
    IF NEW.status IN ('resolved','closed') THEN
      SELECT * INTO v_actor
      FROM public.staff s
      WHERE s.user_id = auth.uid()
        AND s.business_id = NEW.business_id
        AND COALESCE(s.is_active, s.active, true) = true
      LIMIT 1;
      IF v_actor.id IS NULL THEN
        RAISE EXCEPTION 'An active business staff member must resolve the ticket'
          USING ERRCODE = '42501';
      END IF;
      NEW.resolved_at := now();
      NEW.resolved_by := v_actor.id;
    ELSE
      NEW.resolved_at := NULL;
      NEW.resolved_by := NULL;
    END IF;
    RETURN NEW;
  END IF;

  IF NEW.created_at IS DISTINCT FROM OLD.created_at
     AND current_user <> 'postgres' THEN
    RAISE EXCEPTION 'Ticket creation time is server-managed'
      USING ERRCODE = '42501';
  END IF;

  IF NEW.first_response_at IS DISTINCT FROM OLD.first_response_at
     AND current_user <> 'postgres' THEN
    RAISE EXCEPTION 'First response timestamp is server-managed from customer-visible staff replies'
      USING ERRCODE = '42501';
  END IF;

  IF OLD.escalated_at IS NOT NULL THEN
    NEW.escalated_at := OLD.escalated_at;
  END IF;

  IF NEW.status IN ('resolved','closed') AND OLD.status NOT IN ('resolved','closed') THEN
    SELECT * INTO v_actor
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = NEW.business_id
      AND COALESCE(s.is_active, s.active, true) = true
    LIMIT 1;

    IF v_actor.id IS NULL THEN
      RAISE EXCEPTION 'An active business staff member must resolve the ticket'
        USING ERRCODE = '42501';
    END IF;

    NEW.resolved_at := now();
    NEW.resolved_by := v_actor.id;
  ELSIF NEW.status NOT IN ('resolved','closed') AND OLD.status IN ('resolved','closed') THEN
    NEW.resolved_at := NULL;
    NEW.resolved_by := NULL;
  ELSE
    -- Preserve existing server-owned resolution evidence on ordinary updates.
    NEW.resolved_at := OLD.resolved_at;
    NEW.resolved_by := OLD.resolved_by;
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS guard_ticket_sla_timestamps_trg ON public.tickets;
CREATE TRIGGER guard_ticket_sla_timestamps_trg
  BEFORE INSERT OR UPDATE ON public.tickets
  FOR EACH ROW
  EXECUTE FUNCTION public.guard_ticket_sla_timestamps();

COMMENT ON COLUMN public.tickets.resolved_by IS
  'Active business staff member who moved the ticket into resolved/closed state.';
