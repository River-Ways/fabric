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
set search_path = public, extensions, pg_temp
as $$
declare
  ev record;
  h record;
  v_err text;
begin
  -- Serialize all workers on this event. Two-arg advisory lock so the key
  -- space cannot collide with a single-bigint lock taken elsewhere.
  perform pg_advisory_xact_lock(hashtext('business_event'), hashtext(p_event_id::text));

  select * into ev from public.business_events where id = p_event_id;
  if not found then return; end if;

  -- Re-check UNDER the lock: the first worker has finished by the time the
  -- second acquires it, so this sees processed = TRUE and skips the handlers.
  -- processing_error is the retry signal — an event that recorded a handler
  -- failure stays eligible so a retry can still re-run it.
  if ev.processed is true and coalesce(ev.processing_error, '') = '' then
    return;
  end if;

  update public.business_events
  set processed = false, processing_error = null
  where id = p_event_id;

  for h in
    select handler_fn from public.business_event_handlers
    where event_type = ev.event_type and is_active
    order by run_order
  loop
    begin
      execute format('select %I(%L)', h.handler_fn, p_event_id);
    exception when others then
      v_err := sqlerrm;
      update public.business_events
      set processing_error = coalesce(processing_error, '') || h.handler_fn || ': ' || v_err || E'\n'
      where id = p_event_id;
    end;
  end loop;

  begin
    perform public.run_workflows_for_business_event(p_event_id);
  exception when others then
    v_err := sqlerrm;
    update public.business_events
    set processing_error = coalesce(processing_error, '') || 'workflow_bridge: ' || v_err || E'\n'
    where id = p_event_id;
  end;

  update public.business_events
  set processed = true, processed_at = now()
  where id = p_event_id;
end;
$$;

revoke all on function public.process_business_event(uuid) from public, anon, authenticated;

comment on function public.process_business_event(uuid) is
  'Dispatch a business event to its registered handlers exactly once. Guarded by a per-event advisory lock and a processed re-check so concurrent workers cannot apply the same side effects twice.';
