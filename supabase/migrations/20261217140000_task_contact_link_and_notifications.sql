-- 20261217140000_task_contact_link_and_notifications.sql
--
-- (1) An optional task -> contact association, enforced same-business in the DB.
-- (2) Task notifications for assignment, completion and reopening, reusing the
--     canonical `notifications` table and `notification_preferences` rather than
--     introducing a second notification pipeline.
--
-- Notification policy (product decision, 2026-12-17):
--   assignment / reassignment -> current assignee
--   completion                -> task creator (skipped when they are the actor)
--   reopening                 -> current assignee
--   channel: in-app; email remains a separate concern owned by the email subsystem
--
-- Reliability rules implemented here:
--   * AFTER trigger, so a failed task write can never emit a notification
--   * gated on a REAL transition, so a no-op update emits nothing
--   * dedupe_key + partial unique index, so repeated processing cannot duplicate
--   * recipient resolved from staff rows in NEW.business_id, so no cross-tenant leak
--   * notification failure never blocks the business write; it raises a WARNING

-- ---------------------------------------------------------------------------
-- 1. tasks.contact_id
-- ---------------------------------------------------------------------------
ALTER TABLE public.tasks
  ADD COLUMN IF NOT EXISTS contact_id uuid;

DO $fk$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
     WHERE conrelid = 'public.tasks'::regclass AND conname = 'tasks_contact_id_fkey'
  ) THEN
    ALTER TABLE public.tasks
      ADD CONSTRAINT tasks_contact_id_fkey
      FOREIGN KEY (contact_id) REFERENCES public.contacts(id) ON DELETE SET NULL;
  END IF;
END
$fk$;

CREATE INDEX IF NOT EXISTS idx_tasks_contact ON public.tasks(contact_id);

-- Same-business association, enforced by the database rather than the client.
CREATE OR REPLACE FUNCTION public.enforce_task_contact_business()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn$
DECLARE v_contact_business uuid;
BEGIN
  IF NEW.contact_id IS NULL THEN
    RETURN NEW;
  END IF;

  SELECT c.business_id INTO v_contact_business
    FROM public.contacts c WHERE c.id = NEW.contact_id;

  IF v_contact_business IS NULL THEN
    RAISE EXCEPTION 'TASK_CONTACT_NOT_FOUND: contact % does not exist', NEW.contact_id
      USING ERRCODE = '23503';
  END IF;

  IF v_contact_business IS DISTINCT FROM NEW.business_id THEN
    RAISE EXCEPTION 'TASK_CONTACT_BUSINESS_MISMATCH: contact belongs to another business'
      USING ERRCODE = '42501';
  END IF;

  RETURN NEW;
END
$fn$;

DROP TRIGGER IF EXISTS trg_enforce_task_contact_business ON public.tasks;
CREATE TRIGGER trg_enforce_task_contact_business
  BEFORE INSERT OR UPDATE OF contact_id, business_id ON public.tasks
  FOR EACH ROW EXECUTE FUNCTION public.enforce_task_contact_business();

-- ---------------------------------------------------------------------------
-- 2. notification dedupe support
-- ---------------------------------------------------------------------------
ALTER TABLE public.notifications
  ADD COLUMN IF NOT EXISTS dedupe_key text;

CREATE UNIQUE INDEX IF NOT EXISTS uq_notifications_dedupe
  ON public.notifications(business_id, user_id, dedupe_key)
  WHERE dedupe_key IS NOT NULL;

-- ---------------------------------------------------------------------------
-- 3. task activity notifications
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.notify_task_activity()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn$
DECLARE
  v_event      text;
  v_recipient  uuid;
  v_actor      uuid := auth.uid();
  v_pref       boolean;
  v_dedupe     text;
  v_title      text;
  v_body       text;
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.assignee_id IS NULL THEN RETURN NEW; END IF;
    v_event := 'assigned';
  ELSE
    IF NEW.status = 'done' AND OLD.status IS DISTINCT FROM 'done' THEN
      v_event := 'completed';
    ELSIF OLD.status = 'done' AND NEW.status IS DISTINCT FROM 'done' THEN
      v_event := 'reopened';
    ELSIF NEW.assignee_id IS DISTINCT FROM OLD.assignee_id AND NEW.assignee_id IS NOT NULL THEN
      v_event := 'assigned';
    ELSE
      RETURN NEW;
    END IF;
  END IF;

  IF v_event = 'completed' THEN
    SELECT s.user_id INTO v_recipient
      FROM public.staff s
     WHERE s.id = NEW.created_by AND s.business_id = NEW.business_id;
  ELSE
    SELECT s.user_id INTO v_recipient
      FROM public.staff s
     WHERE s.id = NEW.assignee_id AND s.business_id = NEW.business_id;
  END IF;

  IF v_recipient IS NULL THEN RETURN NEW; END IF;
  IF v_actor IS NOT NULL AND v_recipient = v_actor THEN RETURN NEW; END IF;

  SELECT CASE WHEN v_event = 'completed'
              THEN COALESCE(np.task_completed, true)
              ELSE COALESCE(np.task_assigned, true) END
    INTO v_pref
    FROM public.notification_preferences np
   WHERE np.user_id = v_recipient
   LIMIT 1;

  IF v_pref IS FALSE THEN RETURN NEW; END IF;

  v_title := CASE v_event
               WHEN 'completed' THEN 'Task completed'
               WHEN 'reopened'  THEN 'Task reopened'
               ELSE 'Task assigned'
             END;
  v_body  := CASE v_event
               WHEN 'completed' THEN 'A task you created was completed: ' || NEW.title
               WHEN 'reopened'  THEN 'A task assigned to you was reopened: ' || NEW.title
               ELSE 'You were assigned: ' || NEW.title
             END;

  v_dedupe := NEW.id::text || ':' || v_event || ':'
              || COALESCE(NEW.updated_at::text, '') || ':'
              || COALESCE(OLD.updated_at::text, '');

  INSERT INTO public.notifications
    (user_id, business_id, type, title, message, category, channel,
     entity_type, entity_id, action_url, data, dedupe_key)
  VALUES
    (v_recipient, NEW.business_id,
     CASE v_event WHEN 'completed' THEN 'task_completed'
                  WHEN 'reopened'  THEN 'task_reopened'
                  ELSE 'task_assigned' END,
     v_title, v_body, 'task'::notification_category, 'in_app'::notification_channel,
     'task', NEW.id, '/app/tasks',
     jsonb_build_object('event', v_event, 'task_id', NEW.id, 'task_title', NEW.title),
     v_dedupe)
  ON CONFLICT DO NOTHING;

  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'task notification failed for task % (%): %', NEW.id, v_event, SQLERRM;
  RETURN NEW;
END
$fn$;

DROP TRIGGER IF EXISTS trg_notify_task_activity ON public.tasks;
CREATE TRIGGER trg_notify_task_activity
  AFTER INSERT OR UPDATE ON public.tasks
  FOR EACH ROW EXECUTE FUNCTION public.notify_task_activity();

-- ---------------------------------------------------------------------------
-- 4. customer activity history
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.contact_activity(p_contact_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn$
DECLARE
  v_bid     uuid;
  v_contact jsonb;
  v_tasks   jsonb;
BEGIN
  SELECT c.business_id INTO v_bid FROM public.contacts c WHERE c.id = p_contact_id;
  IF v_bid IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'CONTACT_NOT_FOUND');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = v_bid) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
  END IF;

  SELECT to_jsonb(c) INTO v_contact FROM public.contacts c WHERE c.id = p_contact_id;

  SELECT COALESCE(jsonb_agg(to_jsonb(t) ORDER BY t.created_at DESC), '[]'::jsonb)
    INTO v_tasks
    FROM public.tasks t
   WHERE t.contact_id = p_contact_id AND t.business_id = v_bid;

  RETURN jsonb_build_object(
    'ok', true,
    'contact', v_contact,
    'tasks', v_tasks,
    'task_count', jsonb_array_length(v_tasks)
  );
END
$fn$;

REVOKE ALL ON FUNCTION public.contact_activity(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.contact_activity(uuid) TO authenticated;
