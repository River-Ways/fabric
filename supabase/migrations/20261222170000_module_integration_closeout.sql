-- Module integration closeout.
--
-- WHY THIS EXISTS
-- Four core modules each worked on their own and disagreed about the shared
-- facts between them. Every defect below was reproduced against a fully
-- migrated database before it was fixed, and each is asserted by
-- tests/database/34_module_integration_acceptance.sql afterwards.
--
--  1. Projects wrote `jobs`; everything else read `projects`.
--     Dashboard "Active Projects", CapacityPlanning's project picker,
--     tasks.project_id, the ProjectDelayed detector and the project_created /
--     project_completed lifecycle events all key off `projects`. No page wrote
--     it except the template flow, so the Projects module produced rows that
--     the rest of the product could not see. `jobs` is now the construction
--     detail row of a canonical `projects` record (1:1, optional), created and
--     kept in sync by a trigger. One project entity, one identity, two levels
--     of detail.
--
--  2. `jobs.stage` accepted 7 values while the Projects board offered 9.
--     Moving a job to approved / materials_allocated / inspection / invoiced /
--     paid raised `violates check constraint "jobs_stage_check"`, so five of
--     the nine pipeline columns were unreachable. The constraint is widened to
--     the union of both vocabularies; legacy values are preserved.
--
--  3. Automations offered five trigger types that nothing ever fired
--     (deal_created, task_created, task_due_soon, leave_approved,
--     product_low_stock) and seventeen business event types were registered to
--     `handler_global_business_event`, a function that no migration defined.
--     Events landed on the bus, failed dispatch, and were marked processed.
--     The handler now exists and dispatches the five orphan triggers. The
--     already-wired types are deliberately NOT re-dispatched here: 007 attaches
--     direct triggers for them, and routing them twice would double-run every
--     automation.
--
--  4. Two automation actions were false successes: `update_deal` had no branch
--     at all (run recorded as success, nothing changed) and `send_notification`
--     only wrote a log line instead of a notification. Unknown action types are
--     now an error rather than a silent success.
--
--  5. `/app/cashflow` read the `cashflow` table and filtered a `type` column
--     that does not exist (the table has `direction`), and nothing wrote
--     `cashflow` — payments and approved expenses live in their own tables. The
--     page is now served by `business_cashflow()`, which composes the canonical
--     money records at read time instead of maintaining a second ledger.
--
-- Everything here is additive and idempotent.

-- ===========================================================================
-- 1. Projects <-> jobs bridge
-- ===========================================================================

ALTER TABLE public.jobs
  ADD COLUMN IF NOT EXISTS project_id UUID REFERENCES public.projects(id) ON DELETE SET NULL;

CREATE UNIQUE INDEX IF NOT EXISTS idx_jobs_project_unique
  ON public.jobs(project_id) WHERE project_id IS NOT NULL;

-- The two vocabularies are different on purpose: a job has delivery stages, a
-- project has a lifecycle. This is the single place the mapping is defined.
CREATE OR REPLACE FUNCTION public.job_stage_to_project_status(p_stage TEXT)
RETURNS TEXT
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT CASE lower(COALESCE(p_stage, 'enquiry'))
    WHEN 'completed' THEN 'done'
    WHEN 'invoiced'  THEN 'done'
    WHEN 'paid'      THEN 'done'
    WHEN 'won'       THEN 'done'
    WHEN 'cancelled' THEN 'cancelled'
    WHEN 'lost'      THEN 'cancelled'
    WHEN 'on_hold'   THEN 'on_hold'
    ELSE 'active'
  END;
$$;

CREATE OR REPLACE FUNCTION public.sync_job_project()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn$
DECLARE
  v_project_id UUID;
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.project_id IS NULL THEN
      INSERT INTO public.projects (business_id, name, description, status, owner_id, due_date)
      VALUES (
        NEW.business_id,
        NEW.title,
        NULLIF(concat_ws(' - ', NEW.client_name, NEW.type), ''),
        public.job_stage_to_project_status(NEW.stage),
        NEW.staff_id,
        NEW.end_date
      )
      RETURNING id INTO v_project_id;
      NEW.project_id := v_project_id;
    END IF;
    RETURN NEW;
  END IF;

  IF TG_OP = 'UPDATE' THEN
    IF NEW.project_id IS NULL THEN
      -- A legacy row that predates the bridge: create its project on first touch.
      INSERT INTO public.projects (business_id, name, description, status, owner_id, due_date)
      VALUES (
        NEW.business_id,
        NEW.title,
        NULLIF(concat_ws(' - ', NEW.client_name, NEW.type), ''),
        public.job_stage_to_project_status(NEW.stage),
        NEW.staff_id,
        NEW.end_date
      )
      RETURNING id INTO v_project_id;
      NEW.project_id := v_project_id;
      RETURN NEW;
    END IF;

    UPDATE public.projects
       SET name = NEW.title,
           status = public.job_stage_to_project_status(NEW.stage),
           owner_id = NEW.staff_id,
           due_date = NEW.end_date,
           updated_at = NOW()
     WHERE id = NEW.project_id;
    RETURN NEW;
  END IF;

  RETURN NEW;
END;
$fn$;

DROP TRIGGER IF EXISTS jobs_sync_project ON public.jobs;
CREATE TRIGGER jobs_sync_project
  BEFORE INSERT OR UPDATE OF title, stage, end_date, staff_id, client_name, type
  ON public.jobs
  FOR EACH ROW EXECUTE FUNCTION public.sync_job_project();

-- Deleting the delivery detail must not delete the project: tasks, invoices and
-- the activity graph may already reference it. The project is cancelled instead.
CREATE OR REPLACE FUNCTION public.cancel_project_on_job_delete()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn$
BEGIN
  IF OLD.project_id IS NOT NULL THEN
    UPDATE public.projects
       SET status = 'cancelled', updated_at = NOW()
     WHERE id = OLD.project_id;
  END IF;
  RETURN OLD;
END;
$fn$;

DROP TRIGGER IF EXISTS jobs_cancel_project ON public.jobs;
CREATE TRIGGER jobs_cancel_project
  AFTER DELETE ON public.jobs
  FOR EACH ROW EXECUTE FUNCTION public.cancel_project_on_job_delete();

-- Backfill: every existing job gets the project row the rest of the product reads.
DO $do$
DECLARE
  r RECORD;
  v_project_id UUID;
BEGIN
  FOR r IN
    SELECT * FROM public.jobs WHERE project_id IS NULL ORDER BY created_at
  LOOP
    INSERT INTO public.projects (business_id, name, description, status, owner_id, due_date, created_at)
    VALUES (
      r.business_id,
      r.title,
      NULLIF(concat_ws(' - ', r.client_name, r.type), ''),
      public.job_stage_to_project_status(r.stage),
      r.staff_id,
      r.end_date,
      COALESCE(r.created_at, NOW())
    )
    RETURNING id INTO v_project_id;

    UPDATE public.jobs SET project_id = v_project_id WHERE id = r.id;
  END LOOP;
END
$do$;

-- ===========================================================================
-- 2. jobs.stage — accept every stage the Projects board offers
-- ===========================================================================

ALTER TABLE public.jobs DROP CONSTRAINT IF EXISTS jobs_stage_check;
ALTER TABLE public.jobs
  ADD CONSTRAINT jobs_stage_check CHECK (stage IN (
    -- delivery stages the Projects board renders
    'enquiry', 'quoted', 'approved', 'materials_allocated', 'in_progress',
    'inspection', 'completed', 'invoiced', 'paid',
    -- legacy values kept so existing rows and integrations stay valid
    'won', 'lost', 'cancelled'
  ));

-- ===========================================================================
-- 3. Automations: dispatch the lifecycle events nothing was handling
-- ===========================================================================

-- Business event type -> automation trigger_type, for the trigger types that
-- have no direct table trigger in 007_automations.sql. Types already wired
-- there are intentionally absent: dispatching them twice would double-run.
CREATE OR REPLACE FUNCTION public.automation_trigger_for_event(p_event_type TEXT)
RETURNS TEXT
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT CASE lower(COALESCE(p_event_type, ''))
    WHEN 'deal_created'     THEN 'deal_created'
    WHEN 'task_created'     THEN 'task_created'
    WHEN 'taskduesoon'      THEN 'task_due_soon'
    WHEN 'leaveapproved'    THEN 'leave_approved'
    WHEN 'inventorylow'     THEN 'product_low_stock'
    ELSE NULL
  END;
$$;

CREATE OR REPLACE FUNCTION public.handler_global_business_event(p_event_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn$
DECLARE
  ev RECORD;
  v_trigger TEXT;
  v_payload JSONB;
  a RECORD;
BEGIN
  SELECT * INTO ev FROM public.business_events WHERE id = p_event_id;
  IF NOT FOUND THEN
    RETURN;
  END IF;

  v_trigger := public.automation_trigger_for_event(ev.event_type);
  IF v_trigger IS NULL THEN
    -- Handled by a direct trigger, or not an automation trigger at all.
    RETURN;
  END IF;

  v_payload := COALESCE(ev.payload, '{}'::jsonb)
    || jsonb_build_object(
         'event_id', ev.id,
         'event_type', ev.event_type,
         'entity_id', ev.entity_id,
         'entity_type', ev.entity_type,
         'deal_id', CASE WHEN ev.entity_type = 'deals' THEN ev.entity_id END,
         'task_id', CASE WHEN ev.entity_type = 'tasks' THEN ev.entity_id END
       );

  FOR a IN
    SELECT id, trigger_config
      FROM public.automations
     WHERE business_id = ev.business_id
       AND enabled = TRUE
       AND trigger_type = v_trigger
  LOOP
    -- Best-effort per automation: one broken action must not stop the others,
    -- and the failure is already recorded on automation_runs by the executor.
    BEGIN
      PERFORM public.execute_automation_action(a.id, v_payload);
    EXCEPTION WHEN OTHERS THEN
      NULL;
    END;
  END LOOP;
END;
$fn$;

-- The handler was registered by 20260925002000 for these event types; make the
-- registration true for the types this handler now serves, and drop it for the
-- types it deliberately ignores (a registration that resolves to a no-op is
-- indistinguishable from a broken one in the processing_error column).
DELETE FROM public.business_event_handlers
 WHERE handler_fn = 'handler_global_business_event'
   AND event_type NOT IN ('deal_created', 'task_created', 'TaskDueSoon',
                          'LeaveApproved', 'InventoryLow');

INSERT INTO public.business_event_handlers (event_type, handler_fn, run_order, is_active, description)
SELECT v.event_type, 'handler_global_business_event', 100, TRUE, v.note
  FROM (VALUES
    ('deal_created',  'Automations: deal_created trigger'),
    ('task_created',  'Automations: task_created trigger'),
    ('TaskDueSoon',   'Automations: task_due_soon trigger'),
    ('LeaveApproved', 'Automations: leave_approved trigger'),
    ('InventoryLow',  'Automations: product_low_stock trigger')
  ) v(event_type, note)
 WHERE NOT EXISTS (
   SELECT 1 FROM public.business_event_handlers h
    WHERE h.event_type = v.event_type
      AND h.handler_fn = 'handler_global_business_event'
 );

-- InventoryLow is emitted by emit_inventory_low() (059/109). Nothing else needs
-- changing there: the event already reaches the bus.

-- LeaveApproved has no emitter at all. Add one.
DROP TRIGGER IF EXISTS trg_business_event_leave_approved ON public.leave_requests;
CREATE TRIGGER trg_business_event_leave_approved
  AFTER UPDATE OF status ON public.leave_requests
  FOR EACH ROW
  EXECUTE FUNCTION public.emit_business_lifecycle_event('LeaveApproved', 'status', 'approved');

-- TaskDueSoon needs a windowed detector: "due within 24 hours" is a clock fact,
-- not a row change. Idempotent per task per day, like the other detectors.
CREATE OR REPLACE FUNCTION public.detect_tasks_due_soon(p_business_id UUID, p_hours INT DEFAULT 24)
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn$
DECLARE
  v_count INTEGER := 0;
  t RECORD;
  v_already BOOLEAN;
BEGIN
  FOR t IN
    SELECT id, title, due_date, assignee_id, status
      FROM public.tasks
     WHERE business_id = p_business_id
       AND due_date IS NOT NULL
       AND status IN ('todo', 'in_progress')
       AND due_date >= CURRENT_DATE
       AND due_date::timestamp < now() + make_interval(hours => GREATEST(p_hours, 1))
  LOOP
    SELECT EXISTS (
      SELECT 1 FROM public.business_events
       WHERE business_id = p_business_id
         AND event_type = 'TaskDueSoon'
         AND entity_type = 'tasks'
         AND entity_id = t.id
         AND created_at > NOW() - INTERVAL '1 day'
    ) INTO v_already;

    IF NOT v_already THEN
      PERFORM public.emit_business_event(
        p_business_id := p_business_id,
        p_event_type := 'TaskDueSoon',
        p_entity_type := 'tasks',
        p_entity_id := t.id,
        p_payload := jsonb_build_object(
          'title', t.title,
          'due_date', t.due_date,
          'assignee_id', t.assignee_id,
          'status', t.status),
        p_source := 'system'
      );
      v_count := v_count + 1;
    END IF;
  END LOOP;

  RETURN v_count;
END;
$fn$;

CREATE OR REPLACE FUNCTION public.detect_tasks_due_soon_all()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn$
DECLARE
  b RECORD;
  v_total INTEGER := 0;
BEGIN
  FOR b IN SELECT id FROM public.businesses LOOP
    BEGIN
      v_total := v_total + public.detect_tasks_due_soon(b.id);
    EXCEPTION WHEN OTHERS THEN
      NULL;
    END;
  END LOOP;
  RETURN v_total;
END;
$fn$;

-- Schedule the detector where pg_cron is available (guarded, like 051/092).
DO $_$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    BEGIN
      PERFORM cron.unschedule('avenize-tasks-due-soon');
    EXCEPTION WHEN OTHERS THEN
      NULL;
    END;
    PERFORM cron.schedule('avenize-tasks-due-soon', '15 * * * *',
                          'SELECT public.detect_tasks_due_soon_all();');
  END IF;
EXCEPTION WHEN OTHERS THEN
  NULL;
END
$_$;

-- ===========================================================================
-- 4. execute_automation_action — no more false successes
-- ===========================================================================

CREATE OR REPLACE FUNCTION public.execute_automation_action(
  p_automation_id UUID,
  p_trigger_event JSONB
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn$
DECLARE
  v_automation RECORD;
  v_action_type TEXT;
  v_action_config JSONB;
  v_run_id UUID;
  v_recipient RECORD;
BEGIN
  SELECT * INTO v_automation FROM public.automations WHERE id = p_automation_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Automation not found';
  END IF;

  v_action_type := v_automation.action_type;
  v_action_config := COALESCE(v_automation.action_config, '{}'::jsonb);

  INSERT INTO public.automation_runs (automation_id, trigger_event)
  VALUES (p_automation_id, COALESCE(p_trigger_event, '{}'::jsonb))
  RETURNING id INTO v_run_id;

  BEGIN
    IF v_action_type = 'create_task' THEN
      INSERT INTO public.tasks (business_id, title, description, priority, assignee_id, status)
      VALUES (
        v_automation.business_id,
        COALESCE(NULLIF(v_action_config->>'title', ''), v_automation.name),
        REPLACE(REPLACE(COALESCE(v_action_config->>'description', ''),
                        '{{deal_title}}', COALESCE(p_trigger_event->>'deal_title', '')),
                '{{contact_name}}', COALESCE(p_trigger_event->>'contact_name', '')),
        CASE WHEN v_action_config->>'priority' IN ('low','medium','high','urgent')
             THEN v_action_config->>'priority' ELSE 'medium' END,
        NULLIF(v_action_config->>'assignee_id', '')::UUID,
        'todo'
      );

    ELSIF v_action_type = 'send_notification' THEN
      -- Resolve a recipient staff row: explicit staff_id, explicit user_id, or
      -- whoever created the automation.
      SELECT s.id, s.user_id INTO v_recipient
        FROM public.staff s
       WHERE s.business_id = v_automation.business_id
         AND (
           (NULLIF(v_action_config->>'staff_id', '') IS NOT NULL
              AND s.id = (v_action_config->>'staff_id')::UUID)
           OR (NULLIF(v_action_config->>'user_id', '') IS NOT NULL
              AND s.user_id = (v_action_config->>'user_id')::UUID)
           OR (NULLIF(v_action_config->>'staff_id', '') IS NULL
              AND NULLIF(v_action_config->>'user_id', '') IS NULL
              AND s.id = v_automation.created_by)
         )
       LIMIT 1;

      IF v_recipient.id IS NULL THEN
        RAISE EXCEPTION 'No notification recipient for automation %', p_automation_id;
      END IF;

      INSERT INTO public.notifications (business_id, staff_id, user_id, type, title, body, priority)
      VALUES (
        v_automation.business_id,
        v_recipient.id,
        v_recipient.user_id,
        'automation',
        COALESCE(NULLIF(v_action_config->>'title', ''), v_automation.name),
        REPLACE(REPLACE(COALESCE(v_action_config->>'message', v_action_config->>'body', ''),
                        '{{deal_title}}', COALESCE(p_trigger_event->>'deal_title', '')),
                '{{amount}}', COALESCE(p_trigger_event->>'amount', '')),
        'normal'
      );

    ELSIF v_action_type = 'add_to_cashflow' THEN
      -- The canonical cash ledger. `type` is the automation vocabulary
      -- (income/expense); `direction` is the ledger vocabulary (in/out).
      INSERT INTO public.cashflow (business_id, date, description, amount, direction, category, reference_type, reference_id)
      VALUES (
        v_automation.business_id,
        CURRENT_DATE,
        REPLACE(REPLACE(COALESCE(v_action_config->>'description', v_automation.name),
                        '{{deal_title}}', COALESCE(p_trigger_event->>'deal_title', '')),
                '{{amount}}', COALESCE(p_trigger_event->>'amount', '0')),
        COALESCE(NULLIF(v_action_config->>'amount', '')::NUMERIC, 0),
        CASE WHEN lower(COALESCE(v_action_config->>'type', 'income')) IN ('income', 'in', 'credit')
             THEN 'in' ELSE 'out' END,
        v_action_config->>'category',
        'automation',
        p_automation_id
      );

    ELSIF v_action_type = 'award_merit' THEN
      INSERT INTO public.merit_entries (business_id, staff_id, points, reason, awarded_by)
      VALUES (
        v_automation.business_id,
        NULLIF(v_action_config->>'staff_id', '')::UUID,
        COALESCE(NULLIF(v_action_config->>'points', '')::INT, 0),
        REPLACE(COALESCE(v_action_config->>'reason', ''),
                '{{deal_title}}', COALESCE(p_trigger_event->>'deal_title', '')),
        v_automation.created_by
      );

    ELSIF v_action_type = 'post_to_chat' THEN
      INSERT INTO public.messages (channel_id, sender_id, content, message_type)
      VALUES (
        (v_action_config->>'channel_id')::UUID,
        v_automation.created_by,
        REPLACE(REPLACE(COALESCE(v_action_config->>'message', ''),
                        '{{deal_title}}', COALESCE(p_trigger_event->>'deal_title', '')),
                '{{value}}', COALESCE(p_trigger_event->>'value', '0')),
        'text'
      );

    ELSIF v_action_type = 'update_deal' THEN
      IF NULLIF(v_action_config->>'deal_id', '') IS NULL
         AND NULLIF(p_trigger_event->>'deal_id', '') IS NULL THEN
        RAISE EXCEPTION 'update_deal requires a deal_id';
      END IF;

      UPDATE public.deals
         SET stage = COALESCE(NULLIF(v_action_config->>'stage', ''), stage),
             probability = COALESCE(NULLIF(v_action_config->>'probability', '')::INT, probability),
             value = COALESCE(NULLIF(v_action_config->>'value', '')::NUMERIC, value),
             notes = COALESCE(v_action_config->>'notes', notes),
             updated_at = NOW()
       WHERE id = COALESCE(NULLIF(v_action_config->>'deal_id', '')::UUID,
                           NULLIF(p_trigger_event->>'deal_id', '')::UUID)
         AND business_id = v_automation.business_id;

      IF NOT FOUND THEN
        RAISE EXCEPTION 'update_deal found no deal in this business';
      END IF;

    ELSE
      -- An unknown action must fail loudly. Marking the run successful while
      -- doing nothing is the false-success defect this replaces.
      RAISE EXCEPTION 'Unsupported automation action type: %', v_action_type;
    END IF;

    UPDATE public.automations
       SET run_count = run_count + 1, last_run_at = NOW()
     WHERE id = p_automation_id;

    UPDATE public.automation_runs SET status = 'success' WHERE id = v_run_id;

  EXCEPTION WHEN OTHERS THEN
    UPDATE public.automation_runs SET status = 'failed', error_message = SQLERRM WHERE id = v_run_id;
    INSERT INTO public.automation_logs (automation_id, run_id, level, message)
    VALUES (p_automation_id, v_run_id, 'error', SQLERRM);
    RETURN v_run_id;
  END;

  RETURN v_run_id;
END;
$fn$;

-- ===========================================================================
-- 5. Cash flow: compose the canonical money records at read time
-- ===========================================================================

CREATE OR REPLACE FUNCTION public.business_cashflow(
  p_business_id UUID,
  p_from DATE DEFAULT NULL,
  p_to DATE DEFAULT NULL
)
RETURNS TABLE (
  entry_id UUID,
  entry_date DATE,
  direction TEXT,
  amount NUMERIC,
  description TEXT,
  category TEXT,
  source TEXT,
  reference_id UUID
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = p_business_id
  ) THEN
    RETURN;
  END IF;

  RETURN QUERY
  -- Money received: the payment ledger is the record of cash in.
  SELECT p.id, p.date, 'in'::TEXT, p.amount,
         COALESCE(NULLIF(p.reference, ''), 'Payment received'),
         COALESCE(p.payment_method, 'payment'),
         'payment'::TEXT, p.invoice_id
    FROM public.payments p
   WHERE p.business_id = p_business_id
     AND COALESCE(p.status, 'success') <> 'failed'
     AND (p_from IS NULL OR p.date >= p_from)
     AND (p_to IS NULL OR p.date <= p_to)

  UNION ALL

  -- Money spent: approved expense claims are the record of cash out.
  SELECT e.id, e.expense_date, 'out'::TEXT, e.amount,
         e.description,
         'expense',
         'expense_claim'::TEXT, e.id
    FROM public.expense_claims e
   WHERE e.business_id = p_business_id
     AND e.status = 'approved'
     AND (p_from IS NULL OR e.expense_date >= p_from)
     AND (p_to IS NULL OR e.expense_date <= p_to)

  UNION ALL

  -- Manual entries and automation-written entries. These are the only rows the
  -- cashflow table itself holds, and they stay visible.
  SELECT c.id, c.date, c.direction, c.amount,
         c.description,
         c.category,
         COALESCE(c.reference_type, 'manual'),
         c.reference_id
    FROM public.cashflow c
   WHERE c.business_id = p_business_id
     AND (p_from IS NULL OR c.date >= p_from)
     AND (p_to IS NULL OR c.date <= p_to)

  ORDER BY 2 DESC, 1;
END;
$fn$;

-- ===========================================================================
-- 6. Grants (client-facing surface only; internal helpers are revoked in
--    zzzzzzzzzzzzzzzzzzzzzzzzz_module_integration_rpc_closure.sql, which sorts
--    after the 998 blanket grant).
-- ===========================================================================

GRANT EXECUTE ON FUNCTION public.business_cashflow(UUID, DATE, DATE) TO authenticated;
GRANT EXECUTE ON FUNCTION public.job_stage_to_project_status(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.automation_trigger_for_event(TEXT) TO authenticated;
