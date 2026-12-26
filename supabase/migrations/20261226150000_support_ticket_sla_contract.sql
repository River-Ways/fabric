-- Support ticket SLA contract: use the existing per-business sla_policies table.
-- No global or invented SLA targets are inserted. Tickets without a matching
-- configured policy remain explicitly "No SLA configured".

ALTER TABLE public.tickets
  ADD COLUMN IF NOT EXISTS sla_policy_id UUID REFERENCES public.sla_policies(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS first_response_due_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS resolution_due_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS escalation_due_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS escalation_to UUID REFERENCES public.staff(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS escalated_at TIMESTAMPTZ;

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

  v_created_at := COALESCE(NEW.created_at, now());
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
  BEFORE INSERT OR UPDATE OF business_id, category, priority, sla_policy_id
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
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $function$
BEGIN
  IF NEW.sender_type = 'staff' AND COALESCE(NEW.is_internal, false) = false THEN
    UPDATE public.tickets
    SET first_response_at = COALESCE(first_response_at, NEW.created_at)
    WHERE id = NEW.ticket_id
      AND first_response_at IS NULL;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS capture_ticket_first_response_trg ON public.ticket_replies;
CREATE TRIGGER capture_ticket_first_response_trg
  AFTER INSERT ON public.ticket_replies
  FOR EACH ROW
  EXECUTE FUNCTION public.capture_ticket_first_response();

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
