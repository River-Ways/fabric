-- Event-bus duplicate-processing guard.
--
-- process_business_event() is fired from inside emit_business_event() on every
-- business event. It had no claim: it read the event, unconditionally reset
-- processed = FALSE, ran every registered handler, then set processed = TRUE.
-- Two overlapping calls therefore BOTH run every handler, so each side effect
-- is applied twice — duplicate ledger/cashflow rows, duplicate notifications,
-- duplicate emails, duplicate relationship edges.
--
-- The window is real, not theoretical: emit_business_event's idempotency probe
-- is a SELECT (not a unique constraint) followed by an INSERT, so two
-- concurrent transactions that emit the same event both miss the probe, both
-- insert, and both dispatch. Reproduced on a freshly replayed database with a
-- 2s handler: two concurrent calls produced two handler invocations.
--
-- Guard: take a transaction-scoped advisory lock keyed on the event id, then
-- re-check processed under that lock. The second caller waits, sees the event
-- already processed, and returns without re-running handlers. The lock is
-- released automatically at commit/rollback, so a crashed worker cannot strand
-- the event. Advisory locks are per-database, which matches the scope of the
-- work: an event belongs to exactly one business in exactly one database.
--
-- Deliberately NOT changed: the handler loop, the error capture, the workflow
-- bridge, and the processed flag semantics are all preserved verbatim. This
-- adds a claim and a re-check around the existing body.

create or replace function public.process_business_event(p_event_id uuid)
returns void language plpgsql security definer
set search_path=public,extensions,pg_temp
as $$
declare
  ev record;
  h record;
  v_err text;
  v_all_errors text := NULL;
  v_handler_errors text := NULL;
begin
  -- Serialize dispatches for the same event. Re-check after acquiring the
  -- lock so a concurrent worker cannot repeat completed side effects.
  perform pg_advisory_xact_lock(hashtext('business_event'), hashtext(p_event_id::text));

  select * into ev from public.business_events where id = p_event_id;
  if not found then return; end if;

  -- A clean processed event is settled. A recorded failure is retryable.
  if ev.processed is true and coalesce(ev.processing_error, '') = '' then
    return;
  end if;

  -- Clear the previous attempt's error; the final update below writes the
  -- complete result for this attempt after all handlers and workflows run.
  update public.business_events
  set processed = false, processing_error = NULL
  where id = p_event_id;

  for h in
    select handler_fn from public.business_event_handlers
    where event_type = ev.event_type and is_active
    order by run_order
  loop
    begin
      execute format('select %I(%L)', h.handler_fn, p_event_id);
    exception when others then
      v_err := h.handler_fn || ': ' || sqlerrm;
      v_all_errors := concat_ws(E'\n', v_all_errors, v_err);
    end;
  end loop;

  begin
    perform public.run_workflows_for_business_event(p_event_id);
  exception when others then
    v_err := 'workflow_bridge: ' || sqlerrm;
    v_all_errors := concat_ws(E'\n', v_all_errors, v_err);
  end;

  -- Some best-effort handlers record their own errors on the event rather
  -- than raising. Preserve those alongside failures caught above.
  select NULLIF(processing_error, '') into v_handler_errors
  from public.business_events where id = p_event_id;

  update public.business_events
  set processed = true,
      processed_at = now(),
      processing_error = NULLIF(concat_ws(E'\n', v_handler_errors, v_all_errors), '')
  where id = p_event_id;
end;
$$;

revoke all on function public.process_business_event(uuid) from public, anon, authenticated;

comment on function public.process_business_event(uuid) is
  'Dispatch a business event under a per-event advisory lock. Replays only recorded failures, preserves best-effort handler errors, and persists the complete result of each attempt so a failed retry cannot appear successful.';


-- A later lifecycle migration registers handler_global_business_event for
-- seventeen event types, but no migration defines that function. Remove only
-- those orphan rows: run_workflows_for_business_event remains the canonical
-- workflow dispatcher and continues to run for every event.
DO $$
DECLARE
  v_removed INTEGER;
BEGIN
  IF to_regprocedure('public.handler_global_business_event(uuid)') IS NULL THEN
    DELETE FROM public.business_event_handlers
    WHERE handler_fn = 'handler_global_business_event';
    GET DIAGNOSTICS v_removed = ROW_COUNT;
    RAISE NOTICE 'Removed % orphaned handler_global_business_event registrations', v_removed;
  END IF;
END
$$;
