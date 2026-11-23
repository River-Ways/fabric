-- Backfill only the graph projection after the final internal link_entities
-- authorization closure has been applied. This file deliberately sorts after
-- zzzz..._link_entities_internal_callers.sql so the no-JWT migration runner can
-- write derived edges without weakening browser membership checks.
-- Idempotent: link_entities upserts by the canonical edge key.
-- Does not replay process_business_event or unrelated workflows.


-- Reconcile the live event-handler registry back to the intended uniqueness
-- invariant. The production table currently lacks the unique index declared
-- by the original 058 migration; dedupe conservatively before restoring it.
WITH duplicate_state AS (
  SELECT event_type, handler_fn,
         BOOL_AND(is_active) AS all_active,
         MIN(run_order) AS earliest_run_order
  FROM public.business_event_handlers
  GROUP BY event_type, handler_fn
  HAVING COUNT(*) > 1
)
UPDATE public.business_event_handlers AS handler
SET is_active = duplicate_state.all_active,
    run_order = duplicate_state.earliest_run_order
FROM duplicate_state
WHERE handler.event_type = duplicate_state.event_type
  AND handler.handler_fn = duplicate_state.handler_fn;

DELETE FROM public.business_event_handlers AS duplicate
USING public.business_event_handlers AS keeper
WHERE duplicate.event_type = keeper.event_type
  AND duplicate.handler_fn = keeper.handler_fn
  AND duplicate.id > keeper.id;

CREATE UNIQUE INDEX IF NOT EXISTS business_event_handlers_event_type_handler_fn_key
  ON public.business_event_handlers (event_type, handler_fn);

-- 998_create_all_missing_tables.sql blanket-grants table and function access.
-- Re-close this feature's privilege boundaries after that legacy migration.
REVOKE ALL ON TABLE public.business_knowledge_chunks FROM PUBLIC, anon, authenticated;
GRANT SELECT (
  id, business_id, source_type, source_id, chunk_index, title, content,
  search_document, content_hash, embedding, embedding_model, embedding_version,
  metadata, created_at, updated_at
) ON TABLE public.business_knowledge_chunks TO authenticated;

REVOKE ALL ON FUNCTION public.consume_business_memory_rate_limit(UUID, TEXT, INTEGER, INTEGER)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.consume_business_memory_rate_limit(UUID, TEXT, INTEGER, INTEGER)
  TO service_role;

REVOKE ALL ON FUNCTION public.search_business_knowledge_chunks(UUID, extensions.vector, DOUBLE PRECISION, INTEGER)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.search_business_knowledge_chunks(UUID, extensions.vector, DOUBLE PRECISION, INTEGER)
  TO authenticated;

REVOKE ALL ON FUNCTION public.search_business_knowledge_chunks_text(UUID, TEXT, INTEGER)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.search_business_knowledge_chunks_text(UUID, TEXT, INTEGER)
  TO authenticated;

REVOKE ALL ON FUNCTION public.handler_derive_relationships(UUID)
  FROM PUBLIC, anon, authenticated;

DO $backfill$
DECLARE
  ev RECORD;
  staff_row RECORD;
BEGIN
  -- Build membership edges from the authoritative staff table, not only from
  -- historical EmployeeJoined events (some existing staff have no event row).
  FOR staff_row IN
    SELECT id, business_id
    FROM public.staff
    WHERE business_id IS NOT NULL
      AND COALESCE(is_active, active, TRUE) IS TRUE
    ORDER BY business_id, id
  LOOP
    PERFORM public.link_entities(
      staff_row.business_id, 'staff', staff_row.id, 'member_of',
      'business', staff_row.business_id, 'derived', 1.0,
      jsonb_build_object('derivation', 'active staff business membership backfill')
    );
  END LOOP;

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
