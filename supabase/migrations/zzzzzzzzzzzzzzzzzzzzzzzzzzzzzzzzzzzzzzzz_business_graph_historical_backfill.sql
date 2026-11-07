-- Backfill only the graph projection after the final internal link_entities
-- authorization closure has been applied. This file deliberately sorts after
-- zzzz..._link_entities_internal_callers.sql so the no-JWT migration runner can
-- write derived edges without weakening browser membership checks.
-- Idempotent: link_entities upserts by the canonical edge key.
-- Does not replay process_business_event or unrelated workflows.

DO $backfill$
DECLARE
  ev RECORD;
BEGIN
  FOR ev IN
    SELECT id
    FROM public.business_events
    WHERE event_type IN ('DealWon', 'PaymentReceived', 'EmployeeJoined', 'lead_created', 'task_created')
      AND entity_id IS NOT NULL
    ORDER BY occurred_at, id
  LOOP
    PERFORM public.handler_derive_relationships(ev.id);
  END LOOP;
END
$backfill$;
