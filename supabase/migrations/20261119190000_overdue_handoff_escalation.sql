-- Detect overdue, incomplete handoffs and notify both participants plus
-- the business escalation roles. A delivery ledger prevents repeat alerts.
-- The job uses the existing pg_cron infrastructure; no new scheduler service.

CREATE TABLE IF NOT EXISTS public.handoff_escalation_deliveries (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  handoff_id UUID NOT NULL REFERENCES public.handoffs(id) ON DELETE CASCADE,
  deadline_at TIMESTAMPTZ NOT NULL,
  recipient_staff_id UUID NOT NULL REFERENCES public.staff(id) ON DELETE CASCADE,
  delivered_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (handoff_id, deadline_at, recipient_staff_id)
);

ALTER TABLE public.handoff_escalation_deliveries ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.handoff_escalation_deliveries FROM PUBLIC, anon, authenticated;

COMMENT ON TABLE public.handoff_escalation_deliveries IS
  'Private idempotency ledger for overdue handoff escalation notifications.';

CREATE OR REPLACE FUNCTION public.escalate_overdue_handoffs()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn$
DECLARE
  v_handoff RECORD;
  v_recipient RECORD;
  v_count INTEGER := 0;
BEGIN
  -- Only the database scheduler may run this cross-tenant worker.
  IF session_user <> 'postgres' THEN
    RAISE EXCEPTION 'Overdue handoff escalation is internal only';
  END IF;

  FOR v_handoff IN
    SELECT h.id, h.business_id, h.from_staff_id, h.to_staff_id,
           h.context, h.next_action, h.deadline
    FROM public.handoffs h
    WHERE h.status IN ('handed_off', 'accepted')
      AND h.deadline IS NOT NULL
      AND h.deadline <= NOW()
      -- Completed handoffs must leave the bounded batch. Otherwise the same
      -- oldest 500 rows occupy every scheduler run after their alerts are sent.
      -- A failed delivery removes its ledger claim, so that recipient remains
      -- eligible for retry on the next pass.
      AND EXISTS (
        SELECT 1
        FROM public.staff s
        WHERE s.business_id = h.business_id
          AND s.is_active = TRUE
          AND (
            s.id IN (h.from_staff_id, h.to_staff_id)
            OR s.role IN ('owner', 'admin', 'manager', 'team_lead')
          )
          AND NOT EXISTS (
            SELECT 1
            FROM public.handoff_escalation_deliveries d
            WHERE d.handoff_id = h.id
              AND d.deadline_at = h.deadline
              AND d.recipient_staff_id = s.id
          )
      )
    ORDER BY h.deadline, h.id
    LIMIT 500
  LOOP
    FOR v_recipient IN
      SELECT s.id, s.user_id
      FROM public.staff s
      WHERE s.business_id = v_handoff.business_id
        AND s.is_active = TRUE
        AND (
          s.id IN (v_handoff.from_staff_id, v_handoff.to_staff_id)
          OR s.role IN ('owner', 'admin', 'manager', 'team_lead')
        )
    LOOP
      INSERT INTO public.handoff_escalation_deliveries (
        handoff_id, deadline_at, recipient_staff_id
      )
      VALUES (v_handoff.id, v_handoff.deadline, v_recipient.id)
      ON CONFLICT (handoff_id, deadline_at, recipient_staff_id) DO NOTHING;

      IF NOT FOUND THEN
        CONTINUE;
      END IF;

      BEGIN
        INSERT INTO public.notifications (
          business_id, staff_id, type, priority, title, message, link,
          source_type, related_id, is_read, created_at
        )
        VALUES (
          v_handoff.business_id,
          v_recipient.id,
          'handoff_overdue',
          'high',
          'Overdue handoff needs attention',
          LEFT(
            COALESCE(NULLIF(BTRIM(v_handoff.context), ''), 'A handoff is overdue.')
            || CASE WHEN NULLIF(BTRIM(v_handoff.next_action), '') IS NOT NULL
                    THEN ' Next action: ' || BTRIM(v_handoff.next_action) ELSE '' END,
            280
          ),
          '/app/handoffs',
          'handoff_escalation',
          v_handoff.id,
          FALSE,
          NOW()
        );
        v_count := v_count + 1;
      EXCEPTION WHEN OTHERS THEN
        -- Remove the claim so a later scheduler pass can retry delivery.
        DELETE FROM public.handoff_escalation_deliveries
        WHERE handoff_id = v_handoff.id
          AND deadline_at = v_handoff.deadline
          AND recipient_staff_id = v_recipient.id;
        RAISE WARNING 'Could not notify staff % for overdue handoff %: %',
          v_recipient.id, v_handoff.id, SQLERRM;
      END;
    END LOOP;
  END LOOP;

  RETURN v_count;
END;
$fn$;

REVOKE ALL ON FUNCTION public.escalate_overdue_handoffs() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.escalate_overdue_handoffs() TO postgres;

-- Register one named job. pg_cron is optional in bare PostgreSQL test runs.
DO $schedule$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    PERFORM cron.schedule(
      'avenize-escalate-overdue-handoffs',
      '*/10 * * * *',
      'SELECT public.escalate_overdue_handoffs();'
    );
  END IF;
EXCEPTION WHEN OTHERS THEN
  RAISE NOTICE 'Overdue handoff cron registration skipped: %', SQLERRM;
END;
$schedule$;
