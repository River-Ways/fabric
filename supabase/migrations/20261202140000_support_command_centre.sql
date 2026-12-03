-- ============================================================================
-- Avenize Support Command Centre
-- ============================================================================
-- Upgrades the canonical `tickets` module into a complete support operation.
-- This is deliberately NOT a second ticketing system: the case record remains
-- `tickets`, replies remain `ticket_replies`, history remains `ticket_activity`,
-- and every cross-module link points at the canonical CRM / finance / work /
-- conversation / knowledge rows.
--
-- Adds only what the case lifecycle was missing:
--   * configurable status + priority taxonomy (per business)
--   * SLA policies with first-response and resolution clocks
--   * a configurable customer-journey stage model with per-case step instances
--   * an AI suggestion ledger that is proposal-only until a human applies it
--   * tenant-guarded RPCs for the board, detail, journey, insights and AI
--
-- Security posture
--   * every SECURITY DEFINER RPC resolves the caller through get_current_staff()
--     and refuses any business the caller is not a member of
--   * anon/PUBLIC EXECUTE is revoked on every new function
--   * new tables are business-scoped with RLS; writes that matter go through
--     the RPCs (the config tables additionally allow owner/admin writes)
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. Configurable case taxonomy
-- ---------------------------------------------------------------------------

CREATE SEQUENCE IF NOT EXISTS public.support_case_number_seq;

CREATE TABLE IF NOT EXISTS public.support_case_statuses (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  status_key text NOT NULL,
  label text NOT NULL,
  sort_order integer NOT NULL DEFAULT 0,
  category text NOT NULL DEFAULT 'open'
    CHECK (category IN ('open','active','waiting','resolved','closed')),
  is_terminal boolean NOT NULL DEFAULT false,
  is_default boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (business_id, status_key)
);

CREATE TABLE IF NOT EXISTS public.support_case_priorities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  priority_key text NOT NULL,
  label text NOT NULL,
  weight integer NOT NULL DEFAULT 0,
  is_default boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (business_id, priority_key)
);

CREATE TABLE IF NOT EXISTS public.support_sla_policies (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  name text NOT NULL,
  priority_key text,
  first_response_minutes integer NOT NULL CHECK (first_response_minutes > 0),
  resolution_minutes integer NOT NULL CHECK (resolution_minutes > 0),
  is_default boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (business_id, name)
);

CREATE TABLE IF NOT EXISTS public.support_journey_stages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  stage_key text NOT NULL,
  label text NOT NULL,
  sort_order integer NOT NULL DEFAULT 0,
  owner_role text NOT NULL DEFAULT 'staff'
    CHECK (owner_role IN ('owner','admin','manager','team_lead','staff')),
  requires_approval boolean NOT NULL DEFAULT false,
  is_terminal boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (business_id, stage_key)
);

CREATE TABLE IF NOT EXISTS public.support_case_steps (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  case_id uuid NOT NULL REFERENCES public.tickets(id) ON DELETE CASCADE,
  stage_key text NOT NULL,
  sort_order integer NOT NULL DEFAULT 0,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending','active','completed','blocked')),
  assignee_id uuid REFERENCES public.staff(id) ON DELETE SET NULL,
  due_at timestamptz,
  started_at timestamptz,
  completed_at timestamptz,
  approval_required boolean NOT NULL DEFAULT false,
  approved_by uuid REFERENCES public.staff(id) ON DELETE SET NULL,
  approved_at timestamptz,
  note text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (case_id, stage_key)
);

CREATE TABLE IF NOT EXISTS public.support_ai_suggestions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  case_id uuid NOT NULL REFERENCES public.tickets(id) ON DELETE CASCADE,
  kind text NOT NULL
    CHECK (kind IN ('summary','kb_recommendation','reply','next_action','repeat_issue','escalation')),
  title text NOT NULL,
  body text NOT NULL,
  evidence jsonb NOT NULL DEFAULT '{}'::jsonb,
  action jsonb NOT NULL DEFAULT '{}'::jsonb,
  confidence numeric(4,3),
  status text NOT NULL DEFAULT 'proposed'
    CHECK (status IN ('proposed','applied','dismissed','expired')),
  suggestion_key text NOT NULL,
  proposed_by uuid,
  applied_by uuid REFERENCES public.staff(id) ON DELETE SET NULL,
  applied_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (business_id, suggestion_key)
);

-- Additive case columns. The case record stays `tickets`.
ALTER TABLE public.tickets ADD COLUMN IF NOT EXISTS contact_id uuid;
ALTER TABLE public.tickets ADD COLUMN IF NOT EXISTS deal_id uuid;
ALTER TABLE public.tickets ADD COLUMN IF NOT EXISTS invoice_id uuid;
ALTER TABLE public.tickets ADD COLUMN IF NOT EXISTS task_id uuid;
ALTER TABLE public.tickets ADD COLUMN IF NOT EXISTS conversation_id uuid;
ALTER TABLE public.tickets ADD COLUMN IF NOT EXISTS project_id uuid;
ALTER TABLE public.tickets ADD COLUMN IF NOT EXISTS assigned_to uuid;
ALTER TABLE public.tickets ADD COLUMN IF NOT EXISTS sla_policy_id uuid;
ALTER TABLE public.tickets ADD COLUMN IF NOT EXISTS first_response_due_at timestamptz;
ALTER TABLE public.tickets ADD COLUMN IF NOT EXISTS resolution_due_at timestamptz;
ALTER TABLE public.tickets ADD COLUMN IF NOT EXISTS journey_stage_key text;
ALTER TABLE public.tickets ADD COLUMN IF NOT EXISTS escalated_at timestamptz;
ALTER TABLE public.tickets ADD COLUMN IF NOT EXISTS escalation_reason text;
ALTER TABLE public.tickets ADD COLUMN IF NOT EXISTS closed_at timestamptz;
ALTER TABLE public.tickets ADD COLUMN IF NOT EXISTS last_customer_reply_at timestamptz;
ALTER TABLE public.tickets ADD COLUMN IF NOT EXISTS last_staff_reply_at timestamptz;

-- Some environments carry a legacy `assigned_to` mirror; keep it consistent with
-- the canonical `assignee_id` so an older reader never sees a different owner.
UPDATE public.tickets
SET assigned_to = assignee_id
WHERE assigned_to IS NULL AND assignee_id IS NOT NULL;

DO $fk$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'tickets_contact_id_fkey') THEN
    ALTER TABLE public.tickets ADD CONSTRAINT tickets_contact_id_fkey
      FOREIGN KEY (contact_id) REFERENCES public.contacts(id) ON DELETE SET NULL;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'tickets_deal_id_fkey') THEN
    ALTER TABLE public.tickets ADD CONSTRAINT tickets_deal_id_fkey
      FOREIGN KEY (deal_id) REFERENCES public.deals(id) ON DELETE SET NULL;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'tickets_invoice_id_fkey') THEN
    ALTER TABLE public.tickets ADD CONSTRAINT tickets_invoice_id_fkey
      FOREIGN KEY (invoice_id) REFERENCES public.invoices(id) ON DELETE SET NULL;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'tickets_task_id_fkey') THEN
    ALTER TABLE public.tickets ADD CONSTRAINT tickets_task_id_fkey
      FOREIGN KEY (task_id) REFERENCES public.tasks(id) ON DELETE SET NULL;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'tickets_conversation_id_fkey') THEN
    ALTER TABLE public.tickets ADD CONSTRAINT tickets_conversation_id_fkey
      FOREIGN KEY (conversation_id) REFERENCES public.chat_conversations(id) ON DELETE SET NULL;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'tickets_project_id_fkey') THEN
    ALTER TABLE public.tickets ADD CONSTRAINT tickets_project_id_fkey
      FOREIGN KEY (project_id) REFERENCES public.projects(id) ON DELETE SET NULL;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'tickets_sla_policy_id_fkey') THEN
    ALTER TABLE public.tickets ADD CONSTRAINT tickets_sla_policy_id_fkey
      FOREIGN KEY (sla_policy_id) REFERENCES public.support_sla_policies(id) ON DELETE SET NULL;
  END IF;
END
$fk$;

-- Status and priority are now validated against the business configuration.
-- The old hard-coded CHECKs are removed; the trigger below is the authority.
DO $dropchecks$
DECLARE
  c record;
BEGIN
  FOR c IN
    SELECT con.conname
    FROM pg_constraint con
    WHERE con.conrelid = 'public.tickets'::regclass
      AND con.contype = 'c'
      AND EXISTS (
        SELECT 1 FROM pg_attribute a
        WHERE a.attrelid = con.conrelid
          AND a.attnum = ANY (con.conkey)
          AND a.attname IN ('status', 'priority')
      )
      AND (
        pg_get_constraintdef(con.oid) ILIKE '%''open''%'
        OR pg_get_constraintdef(con.oid) ILIKE '%''in_progress''%'
        OR pg_get_constraintdef(con.oid) ILIKE '%''low''%'
        OR pg_get_constraintdef(con.oid) ILIKE '%''medium''%'
      )
  LOOP
    EXECUTE format('ALTER TABLE public.tickets DROP CONSTRAINT IF EXISTS %I', c.conname);
  END LOOP;
END
$dropchecks$;

CREATE INDEX IF NOT EXISTS idx_support_statuses_business
  ON public.support_case_statuses(business_id, sort_order);
CREATE INDEX IF NOT EXISTS idx_support_priorities_business
  ON public.support_case_priorities(business_id, weight DESC);
CREATE INDEX IF NOT EXISTS idx_support_steps_case
  ON public.support_case_steps(case_id, sort_order);
CREATE INDEX IF NOT EXISTS idx_support_suggestions_case
  ON public.support_ai_suggestions(case_id, status);
CREATE INDEX IF NOT EXISTS idx_tickets_business_status
  ON public.tickets(business_id, status);
CREATE INDEX IF NOT EXISTS idx_tickets_business_assignee
  ON public.tickets(business_id, assignee_id);
CREATE INDEX IF NOT EXISTS idx_tickets_business_resolution_due
  ON public.tickets(business_id, resolution_due_at);

-- Direct table writes are a second path into the case record. The RPCs validate
-- links, but PostgREST can update `tickets` directly under the existing RLS
-- policy, so the same-business invariant must be enforced on the table itself.
CREATE OR REPLACE FUNCTION public.support_validate_ticket_links()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
BEGIN
  IF NEW.contact_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM contacts WHERE id = NEW.contact_id AND business_id = NEW.business_id
  ) THEN
    RAISE EXCEPTION 'Linked contact does not belong to this business' USING ERRCODE = '42501';
  END IF;

  IF NEW.customer_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM contacts WHERE id = NEW.customer_id AND business_id = NEW.business_id
  ) THEN
    RAISE EXCEPTION 'Linked customer does not belong to this business' USING ERRCODE = '42501';
  END IF;

  -- `customer_id` is the legacy alias for `contact_id`. Keep the two columns
  -- identical so a legacy reader cannot resolve a different contact than the
  -- support views.
  IF NEW.contact_id IS NOT NULL AND NEW.customer_id IS NOT NULL
     AND NEW.contact_id <> NEW.customer_id THEN
    RAISE EXCEPTION 'contact_id and customer_id must refer to the same contact'
      USING ERRCODE = '22023';
  END IF;
  IF NEW.contact_id IS NOT NULL THEN
    NEW.customer_id := NEW.contact_id;
  ELSIF NEW.customer_id IS NOT NULL THEN
    NEW.contact_id := NEW.customer_id;
  END IF;

  IF NEW.assignee_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM staff WHERE id = NEW.assignee_id AND business_id = NEW.business_id
  ) THEN
    RAISE EXCEPTION 'Linked assignee does not belong to this business' USING ERRCODE = '42501';
  END IF;

  IF NEW.deal_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM deals WHERE id = NEW.deal_id AND business_id = NEW.business_id
  ) THEN
    RAISE EXCEPTION 'Linked deal does not belong to this business' USING ERRCODE = '42501';
  END IF;

  IF NEW.invoice_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM invoices WHERE id = NEW.invoice_id AND business_id = NEW.business_id
  ) THEN
    RAISE EXCEPTION 'Linked invoice does not belong to this business' USING ERRCODE = '42501';
  END IF;

  IF NEW.task_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM tasks WHERE id = NEW.task_id AND business_id = NEW.business_id
  ) THEN
    RAISE EXCEPTION 'Linked task does not belong to this business' USING ERRCODE = '42501';
  END IF;

  IF NEW.conversation_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM chat_conversations WHERE id = NEW.conversation_id AND business_id = NEW.business_id
  ) THEN
    RAISE EXCEPTION 'Linked conversation does not belong to this business' USING ERRCODE = '42501';
  END IF;

  IF NEW.project_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM projects WHERE id = NEW.project_id AND business_id = NEW.business_id
  ) THEN
    RAISE EXCEPTION 'Linked project does not belong to this business' USING ERRCODE = '42501';
  END IF;

  IF NEW.sla_policy_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM support_sla_policies WHERE id = NEW.sla_policy_id AND business_id = NEW.business_id
  ) THEN
    RAISE EXCEPTION 'Linked SLA policy does not belong to this business' USING ERRCODE = '42501';
  END IF;

  RETURN NEW;
END
$fn$;

DROP TRIGGER IF EXISTS support_validate_ticket_links ON public.tickets;
CREATE TRIGGER support_validate_ticket_links
  BEFORE INSERT OR UPDATE OF business_id, contact_id, customer_id, assignee_id, deal_id, invoice_id,
    task_id, conversation_id, project_id, sla_policy_id
  ON public.tickets
  FOR EACH ROW
  EXECUTE FUNCTION public.support_validate_ticket_links();

-- ---------------------------------------------------------------------------
-- 2. Defaults, validation and SLA helpers
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.support_seed_defaults(p_business_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
BEGIN
  IF p_business_id IS NULL THEN
    RETURN;
  END IF;

  -- Seed once. Re-seeding on every case would restore a status an owner
  -- deliberately deleted, and could leave two defaults.
  IF EXISTS (SELECT 1 FROM support_case_statuses WHERE business_id = p_business_id) THEN
    RETURN;
  END IF;

  INSERT INTO support_case_statuses
    (business_id, status_key, label, sort_order, category, is_terminal, is_default)
  VALUES
    (p_business_id, 'open',        'Open',                0, 'open',     false, true),
    (p_business_id, 'in_progress', 'In progress',         1, 'active',   false, false),
    (p_business_id, 'waiting',     'Waiting on customer', 2, 'waiting',  false, false),
    (p_business_id, 'resolved',    'Resolved',            3, 'resolved', false, false),
    (p_business_id, 'closed',      'Closed',              4, 'closed',   true,  false)
  ON CONFLICT (business_id, status_key) DO NOTHING;

  INSERT INTO support_case_priorities
    (business_id, priority_key, label, weight, is_default)
  VALUES
    (p_business_id, 'low',    'Low',    1, false),
    (p_business_id, 'medium', 'Medium', 2, true),
    (p_business_id, 'high',   'High',   3, false),
    (p_business_id, 'urgent', 'Urgent', 4, false)
  ON CONFLICT (business_id, priority_key) DO NOTHING;

  INSERT INTO support_sla_policies
    (business_id, name, priority_key, first_response_minutes, resolution_minutes, is_default)
  VALUES
    (p_business_id, 'Urgent',   'urgent', 15,  240,  false),
    (p_business_id, 'High',     'high',   60,  480,  false),
    (p_business_id, 'Standard', 'medium', 240, 1440, true),
    (p_business_id, 'Low',      'low',    480, 4320, false)
  ON CONFLICT (business_id, name) DO NOTHING;

  INSERT INTO support_journey_stages
    (business_id, stage_key, label, sort_order, owner_role, requires_approval, is_terminal)
  VALUES
    (p_business_id, 'triage',      'Triage and classify',    0, 'team_lead', false, false),
    (p_business_id, 'investigate', 'Investigate',            1, 'staff',     false, false),
    (p_business_id, 'resolve',     'Resolve',                2, 'staff',     false, false),
    (p_business_id, 'confirm',     'Confirm with customer',  3, 'team_lead', true,  true)
  ON CONFLICT (business_id, stage_key) DO NOTHING;
END
$fn$;

CREATE OR REPLACE FUNCTION public.support_validate_case_taxonomy()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
BEGIN
  IF NEW.business_id IS NULL THEN
    RETURN NEW;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM support_case_statuses
    WHERE business_id = NEW.business_id AND status_key = NEW.status
  ) THEN
    PERFORM support_seed_defaults(NEW.business_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM support_case_statuses
    WHERE business_id = NEW.business_id AND status_key = NEW.status
  ) THEN
    RAISE EXCEPTION 'Unknown support status "%" for this business', NEW.status
      USING ERRCODE = '22023';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM support_case_priorities
    WHERE business_id = NEW.business_id AND priority_key = NEW.priority
  ) THEN
    PERFORM support_seed_defaults(NEW.business_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM support_case_priorities
    WHERE business_id = NEW.business_id AND priority_key = NEW.priority
  ) THEN
    RAISE EXCEPTION 'Unknown support priority "%" for this business', NEW.priority
      USING ERRCODE = '22023';
  END IF;

  -- Keep the legacy `assigned_to` column consistent with the canonical
  -- `assignee_id`. Older pages read `assigned_to`; new writes use assignee_id.
  IF NEW.assignee_id IS NOT NULL AND NEW.assigned_to IS DISTINCT FROM NEW.assignee_id THEN
    NEW.assigned_to := NEW.assignee_id;
  ELSIF NEW.assignee_id IS NULL AND NEW.assigned_to IS NOT NULL THEN
    NEW.assignee_id := NEW.assigned_to;
  END IF;

  RETURN NEW;
END
$fn$;

DROP TRIGGER IF EXISTS support_validate_case_taxonomy_trg ON public.tickets;
CREATE TRIGGER support_validate_case_taxonomy_trg
  BEFORE INSERT OR UPDATE OF status, priority, assignee_id, assigned_to, business_id
  ON public.tickets
  FOR EACH ROW EXECUTE FUNCTION public.support_validate_case_taxonomy();

CREATE OR REPLACE FUNCTION public.support_apply_sla(p_case_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_case record;
  v_policy record;
BEGIN
  SELECT * INTO v_case FROM tickets WHERE id = p_case_id;
  IF NOT FOUND THEN
    RETURN;
  END IF;

  PERFORM support_seed_defaults(v_case.business_id);

  SELECT * INTO v_policy
  FROM support_sla_policies p
  WHERE p.business_id = v_case.business_id
    AND (p.priority_key = v_case.priority OR p.priority_key IS NULL)
  ORDER BY (p.priority_key IS NOT NULL) DESC, p.is_default DESC
  LIMIT 1;

  IF v_policy.id IS NULL THEN
    RETURN;
  END IF;

  UPDATE tickets
  SET sla_policy_id = v_policy.id,
      first_response_due_at = COALESCE(v_case.created_at, now())
        + make_interval(mins => v_policy.first_response_minutes),
      resolution_due_at = COALESCE(v_case.created_at, now())
        + make_interval(mins => v_policy.resolution_minutes)
  WHERE id = p_case_id;
END
$fn$;

CREATE OR REPLACE FUNCTION public.support_sla_state(
  p_created_at timestamptz,
  p_resolved_at timestamptz,
  p_resolution_due_at timestamptz
)
RETURNS text
LANGUAGE sql
STABLE
AS $fn$
  SELECT CASE
    WHEN p_resolution_due_at IS NULL THEN 'pending'
    WHEN p_resolved_at IS NOT NULL THEN
      CASE WHEN p_resolved_at > p_resolution_due_at THEN 'breached' ELSE 'met' END
    WHEN now() > p_resolution_due_at THEN 'breached'
    WHEN p_resolution_due_at - now()
         < (p_resolution_due_at - COALESCE(p_created_at, now())) * 0.25 THEN 'at_risk'
    ELSE 'on_track'
  END
$fn$;

CREATE OR REPLACE FUNCTION public.support_first_response_state(
  p_created_at timestamptz,
  p_first_response_at timestamptz,
  p_first_response_due_at timestamptz
)
RETURNS text
LANGUAGE sql
STABLE
AS $fn$
  SELECT CASE
    WHEN p_first_response_due_at IS NULL THEN 'pending'
    WHEN p_first_response_at IS NOT NULL THEN
      CASE WHEN p_first_response_at > p_first_response_due_at THEN 'breached' ELSE 'met' END
    WHEN now() > p_first_response_due_at THEN 'breached'
    WHEN p_first_response_due_at - now()
         < (p_first_response_due_at - COALESCE(p_created_at, now())) * 0.25 THEN 'at_risk'
    ELSE 'on_track'
  END
$fn$;
-- ---------------------------------------------------------------------------
-- 3. Shared case helpers (event, notification, activity)
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.support_emit_event(
  p_business_id uuid,
  p_event_type text,
  p_case_id uuid,
  p_actor_id uuid,
  p_payload jsonb DEFAULT '{}'::jsonb
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
BEGIN
  PERFORM emit_business_event(
    p_business_id => p_business_id,
    p_event_type => p_event_type,
    p_entity_type => 'ticket',
    p_entity_id => p_case_id,
    p_payload => COALESCE(p_payload, '{}'::jsonb),
    p_source => 'staff',
    p_actor_id => p_actor_id
  );
EXCEPTION WHEN others THEN
  -- The event bus is telemetry: a bus failure must never roll back the case write.
  NULL;
END
$fn$;

CREATE OR REPLACE FUNCTION public.support_notify_staff(
  p_business_id uuid,
  p_staff_id uuid,
  p_title text,
  p_message text,
  p_case_id uuid,
  p_priority text DEFAULT 'normal'
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_user uuid;
BEGIN
  SELECT user_id INTO v_user
  FROM staff
  WHERE id = p_staff_id
    AND business_id = p_business_id
    AND COALESCE(active, true);

  IF v_user IS NULL THEN
    RETURN;
  END IF;

  INSERT INTO notifications
    (business_id, user_id, staff_id, type, title, message, body, link,
     source_type, source_id, priority, category, channel)
  VALUES
    (p_business_id, v_user, p_staff_id, 'support', p_title, p_message, p_message,
     '/app/tickets?case=' || p_case_id::text, 'support_case', p_case_id,
     p_priority, 'task', 'both');
EXCEPTION WHEN others THEN
  NULL;
END
$fn$;

CREATE OR REPLACE FUNCTION public.support_notify_roles(
  p_business_id uuid,
  p_roles text[],
  p_title text,
  p_message text,
  p_case_id uuid,
  p_priority text DEFAULT 'normal'
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
BEGIN
  INSERT INTO notifications
    (business_id, user_id, staff_id, type, title, message, body, link,
     source_type, source_id, priority, category, channel)
  SELECT p_business_id, s.user_id, s.id, 'support', p_title, p_message, p_message,
         '/app/tickets?case=' || p_case_id::text, 'support_case', p_case_id,
         p_priority, 'task', 'both'
  FROM staff s
  WHERE s.business_id = p_business_id
    AND s.role = ANY(p_roles)
    AND COALESCE(s.active, true)
    AND s.user_id IS NOT NULL;
EXCEPTION WHEN others THEN
  NULL;
END
$fn$;

CREATE OR REPLACE FUNCTION public.support_log_activity(
  p_case_id uuid,
  p_staff_id uuid,
  p_action text,
  p_details jsonb DEFAULT '{}'::jsonb
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
BEGIN
  INSERT INTO ticket_activity(ticket_id, staff_id, action, details)
  VALUES (p_case_id, p_staff_id, p_action, COALESCE(p_details, '{}'::jsonb));
END
$fn$;

-- Keep the reply clocks current. The legacy `set_first_response` trigger only
-- fired on a ticket UPDATE; a reply insert did not update the ticket at all.
CREATE OR REPLACE FUNCTION public.support_on_reply()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
BEGIN
  UPDATE tickets
  SET first_response_at = CASE
        WHEN NEW.sender_type = 'staff' AND NEW.is_internal IS NOT TRUE
          AND first_response_at IS NULL THEN NEW.created_at
        ELSE first_response_at END,
      last_staff_reply_at = CASE
        WHEN NEW.sender_type = 'staff' THEN NEW.created_at
        ELSE last_staff_reply_at END,
      last_customer_reply_at = CASE
        WHEN NEW.sender_type = 'customer' THEN NEW.created_at
        ELSE last_customer_reply_at END,
      updated_at = now()
  WHERE id = NEW.ticket_id;
  RETURN NEW;
END
$fn$;

DROP TRIGGER IF EXISTS support_on_reply_trg ON public.ticket_replies;
CREATE TRIGGER support_on_reply_trg
  AFTER INSERT ON public.ticket_replies
  FOR EACH ROW EXECUTE FUNCTION public.support_on_reply();

-- The legacy trigger runs on ticket updates and would otherwise restore an
-- internal note as the first response. Keep it aligned with support_on_reply.
CREATE OR REPLACE FUNCTION public.set_first_response()
RETURNS trigger
LANGUAGE plpgsql
AS $fn$
BEGIN
  IF NEW.first_response_at IS NULL AND EXISTS (
    SELECT 1 FROM ticket_replies
    WHERE ticket_id = NEW.id AND sender_type = 'staff' AND is_internal IS NOT TRUE
  ) THEN
    NEW.first_response_at := (
      SELECT MIN(created_at) FROM ticket_replies
      WHERE ticket_id = NEW.id AND sender_type = 'staff' AND is_internal IS NOT TRUE
    );
  END IF;
  RETURN NEW;
END
$fn$;

-- ---------------------------------------------------------------------------
-- 4. Case lifecycle RPCs
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.support_case_create(
  p_business_id uuid,
  p_subject text,
  p_description text DEFAULT NULL,
  p_priority text DEFAULT NULL,
  p_source text DEFAULT 'in_app',
  p_contact_id uuid DEFAULT NULL,
  p_customer_name text DEFAULT NULL,
  p_customer_email text DEFAULT NULL,
  p_assignee_id uuid DEFAULT NULL,
  p_category text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_staff record;
  v_contact record;
  v_customer_name text;
  v_customer_email text;
  v_assignee record;
  v_case tickets;
  v_status text;
  v_priority text;
  v_seq bigint;
  v_number text;
BEGIN
  SELECT * INTO v_staff
  FROM get_current_staff()
  WHERE business_id = p_business_id
  LIMIT 1;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Not a member of this business' USING ERRCODE = '42501';
  END IF;

  IF COALESCE(btrim(p_subject), '') = '' THEN
    RAISE EXCEPTION 'A case subject is required' USING ERRCODE = '22023';
  END IF;

  IF COALESCE(p_source, 'in_app') NOT IN ('in_app', 'email', 'chat', 'phone', 'social') THEN
    RAISE EXCEPTION 'Unsupported case source "%"', p_source USING ERRCODE = '22023';
  END IF;

  PERFORM support_seed_defaults(p_business_id);

  SELECT status_key INTO v_status
  FROM support_case_statuses
  WHERE business_id = p_business_id AND is_default
  ORDER BY sort_order
  LIMIT 1;
  v_status := COALESCE(v_status, 'open');

  SELECT priority_key INTO v_priority
  FROM support_case_priorities
  WHERE business_id = p_business_id AND is_default
  ORDER BY weight DESC
  LIMIT 1;
  v_priority := COALESCE(p_priority, v_priority, 'medium');

  v_customer_name := NULLIF(btrim(COALESCE(p_customer_name, '')), '');
  v_customer_email := NULLIF(btrim(COALESCE(p_customer_email, '')), '');

  IF p_contact_id IS NOT NULL THEN
    SELECT * INTO v_contact
    FROM contacts
    WHERE id = p_contact_id AND business_id = p_business_id;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Contact does not belong to this business' USING ERRCODE = '42501';
    END IF;
    v_customer_name := COALESCE(v_customer_name, v_contact.name);
    v_customer_email := COALESCE(v_customer_email, v_contact.email);
  END IF;

  IF p_assignee_id IS NOT NULL THEN
    SELECT * INTO v_assignee
    FROM staff
    WHERE id = p_assignee_id
      AND business_id = p_business_id
      AND COALESCE(active, true);
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Assignee is not an active member of this business' USING ERRCODE = '42501';
    END IF;
  END IF;

  v_seq := nextval('public.support_case_number_seq');
  v_number := 'SUP-' || to_char(now(), 'YYYYMMDD') || '-' ||
              CASE WHEN length(v_seq::text) >= 4 THEN v_seq::text
                   ELSE lpad(v_seq::text, 4, '0') END;

  INSERT INTO tickets
    (business_id, ticket_number, subject, description, status, priority, category,
     source, customer_name, customer_email, contact_id, customer_id, assignee_id, assigned_to, created_by)
  VALUES
    (p_business_id, v_number, btrim(p_subject),
     NULLIF(btrim(COALESCE(p_description, '')), ''),
     v_status, v_priority, p_category,
     COALESCE(p_source, 'in_app'),
     v_customer_name,
     v_customer_email,
     p_contact_id, p_contact_id, p_assignee_id, p_assignee_id, v_staff.id)
  RETURNING * INTO v_case;

  PERFORM support_apply_sla(v_case.id);

  -- support_apply_sla writes the SLA deadlines back to the row; reload before
  -- copying the due date into the journey steps.
  SELECT * INTO v_case FROM tickets WHERE id = v_case.id;

  INSERT INTO support_case_steps
    (business_id, case_id, stage_key, sort_order, status, assignee_id, due_at,
     approval_required, started_at)
  SELECT p_business_id, v_case.id, s.stage_key, s.sort_order,
         CASE WHEN s.sort_order = 0 THEN 'active' ELSE 'pending' END,
         COALESCE(p_assignee_id, v_staff.id),
         v_case.resolution_due_at,
         s.requires_approval,
         CASE WHEN s.sort_order = 0 THEN now() ELSE NULL END
  FROM support_journey_stages s
  WHERE s.business_id = p_business_id
  ON CONFLICT (case_id, stage_key) DO NOTHING;

  UPDATE tickets
  SET journey_stage_key = (
    SELECT stage_key FROM support_case_steps
    WHERE case_id = v_case.id AND status = 'active'
    ORDER BY sort_order LIMIT 1
  )
  WHERE id = v_case.id;

  PERFORM support_log_activity(v_case.id, v_staff.id, 'created',
    jsonb_build_object('status', v_status, 'priority', v_case.priority,
                       'channel', v_case.source, 'case_number', v_number));

  PERFORM support_emit_event(p_business_id, 'SupportCaseOpened', v_case.id, v_staff.id,
    jsonb_build_object('case_number', v_number, 'priority', v_case.priority,
                       'channel', v_case.source, 'contact_id', p_contact_id));

  IF p_assignee_id IS NOT NULL THEN
    PERFORM support_notify_staff(p_business_id, p_assignee_id,
      'Case ' || v_number || ' assigned to you', btrim(p_subject), v_case.id);
  END IF;

  SELECT * INTO v_case FROM tickets WHERE id = v_case.id;
  RETURN to_jsonb(v_case);
END
$fn$;

CREATE OR REPLACE FUNCTION public.support_case_update(
  p_case_id uuid,
  p_subject text DEFAULT NULL,
  p_description text DEFAULT NULL,
  p_category text DEFAULT NULL,
  p_priority text DEFAULT NULL,
  p_contact_id uuid DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_case tickets;
  v_staff record;
  v_before jsonb;
BEGIN
  SELECT * INTO v_case FROM tickets WHERE id = p_case_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Case not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_staff
  FROM get_current_staff()
  WHERE business_id = v_case.business_id
  LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Not a member of this business' USING ERRCODE = '42501';
  END IF;

  IF p_contact_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM contacts WHERE id = p_contact_id AND business_id = v_case.business_id
  ) THEN
    RAISE EXCEPTION 'Contact does not belong to this business' USING ERRCODE = '42501';
  END IF;

  v_before := jsonb_build_object('subject', v_case.subject, 'priority', v_case.priority,
                                 'category', v_case.category, 'contact_id', v_case.contact_id);

  UPDATE tickets
  SET subject = COALESCE(NULLIF(btrim(COALESCE(p_subject, '')), ''), subject),
      description = COALESCE(p_description, description),
      category = COALESCE(p_category, category),
      priority = COALESCE(p_priority, priority),
      contact_id = COALESCE(p_contact_id, contact_id),
      customer_id = COALESCE(p_contact_id, customer_id)
  WHERE id = p_case_id;

  IF p_priority IS NOT NULL AND p_priority IS DISTINCT FROM v_case.priority THEN
    PERFORM support_apply_sla(p_case_id);
  END IF;

  PERFORM support_log_activity(p_case_id, v_staff.id, 'updated',
    jsonb_build_object('before', v_before, 'after',
      jsonb_build_object('subject', COALESCE(p_subject, v_case.subject),
                         'priority', COALESCE(p_priority, v_case.priority),
                         'category', COALESCE(p_category, v_case.category))));

  PERFORM support_emit_event(v_case.business_id, 'SupportCaseUpdated', p_case_id, v_staff.id,
    jsonb_build_object('priority', COALESCE(p_priority, v_case.priority)));

  SELECT * INTO v_case FROM tickets WHERE id = p_case_id;
  RETURN to_jsonb(v_case);
END
$fn$;

CREATE OR REPLACE FUNCTION public.support_case_transition(
  p_case_id uuid,
  p_status text,
  p_note text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_case tickets;
  v_staff record;
  v_to_category text;
  v_from_category text;
  v_sla text;
BEGIN
  SELECT * INTO v_case FROM tickets WHERE id = p_case_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Case not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_staff
  FROM get_current_staff()
  WHERE business_id = v_case.business_id
  LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Not a member of this business' USING ERRCODE = '42501';
  END IF;

  PERFORM support_seed_defaults(v_case.business_id);

  SELECT category INTO v_to_category
  FROM support_case_statuses
  WHERE business_id = v_case.business_id AND status_key = p_status;
  IF v_to_category IS NULL THEN
    RAISE EXCEPTION 'Unknown support status "%"', p_status USING ERRCODE = '22023';
  END IF;

  SELECT category INTO v_from_category
  FROM support_case_statuses
  WHERE business_id = v_case.business_id AND status_key = v_case.status;
  v_from_category := COALESCE(v_from_category, 'open');

  -- Skipping resolution is consequential: a case may not be closed straight
  -- from an open/active/waiting state without a manager-level actor.
  IF v_to_category = 'closed'
     AND v_from_category NOT IN ('resolved', 'closed')
     AND v_staff.role NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Closing an unresolved case needs an owner, admin or manager'
      USING ERRCODE = '42501';
  END IF;

  IF p_status = v_case.status THEN
    RETURN jsonb_build_object('ok', true, 'unchanged', true, 'status', p_status);
  END IF;

  -- A consequential journey step must be approved explicitly before the case
  -- can be resolved. Completing it as a side effect of the status change would
  -- let a staff member bypass the manager-only approval action.
  IF v_to_category IN ('resolved', 'closed') AND EXISTS (
    SELECT 1 FROM support_case_steps
    WHERE case_id = p_case_id
      AND approval_required
      AND status <> 'completed'
      AND approved_at IS NULL
  ) THEN
    RAISE EXCEPTION 'A manager must approve the outstanding consequential journey step before this case can be resolved'
      USING ERRCODE = '42501';
  END IF;

  UPDATE tickets
  SET status = p_status,
      resolved_at = CASE WHEN v_to_category IN ('resolved', 'closed')
                         THEN COALESCE(resolved_at, now()) ELSE NULL END,
      closed_at = CASE WHEN v_to_category = 'closed'
                       THEN COALESCE(closed_at, now()) ELSE NULL END
  WHERE id = p_case_id;

  IF v_to_category IN ('resolved', 'closed') THEN
    UPDATE support_case_steps
    SET status = 'completed', completed_at = COALESCE(completed_at, now())
    WHERE case_id = p_case_id AND status <> 'completed'
      AND (NOT approval_required OR approved_at IS NOT NULL);
  ELSIF v_from_category IN ('resolved', 'closed') THEN
    -- Reopen: reset the journey so the case has a live step again.
    UPDATE support_case_steps SET status = 'pending', started_at = NULL, completed_at = NULL
    WHERE case_id = p_case_id;
    UPDATE support_case_steps SET status = 'active', started_at = now()
    WHERE id = (SELECT id FROM support_case_steps WHERE case_id = p_case_id
                ORDER BY sort_order LIMIT 1);
  END IF;

  PERFORM support_log_activity(p_case_id, v_staff.id, 'status_changed',
    jsonb_build_object('from', v_case.status, 'to', p_status, 'note', p_note));

  PERFORM support_emit_event(v_case.business_id, 'SupportCaseStatusChanged', p_case_id, v_staff.id,
    jsonb_build_object('from', v_case.status, 'to', p_status,
                       'priority', v_case.priority, 'note', p_note));

  IF v_case.assignee_id IS NOT NULL AND v_case.assignee_id <> v_staff.id THEN
    PERFORM support_notify_staff(v_case.business_id, v_case.assignee_id,
      'Case ' || COALESCE(v_case.ticket_number, '') || ' is now ' || p_status,
      v_case.subject, p_case_id);
  END IF;

  v_sla := support_sla_state(v_case.created_at, v_case.resolved_at, v_case.resolution_due_at);
  RETURN jsonb_build_object('ok', true, 'status', p_status, 'sla_state', v_sla);
END
$fn$;

CREATE OR REPLACE FUNCTION public.support_case_assign(
  p_case_id uuid,
  p_assignee_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_case tickets;
  v_staff record;
  v_assignee record;
BEGIN
  SELECT * INTO v_case FROM tickets WHERE id = p_case_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Case not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_staff FROM get_current_staff()
  WHERE business_id = v_case.business_id LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Not a member of this business' USING ERRCODE = '42501';
  END IF;

  IF p_assignee_id IS NOT NULL THEN
    SELECT * INTO v_assignee FROM staff
    WHERE id = p_assignee_id AND business_id = v_case.business_id
      AND COALESCE(active, true);
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Assignee is not an active member of this business' USING ERRCODE = '42501';
    END IF;
  END IF;

  UPDATE tickets
  SET assignee_id = p_assignee_id, assigned_to = p_assignee_id
  WHERE id = p_case_id;

  UPDATE support_case_steps
  SET assignee_id = p_assignee_id
  WHERE case_id = p_case_id AND status IN ('active', 'pending');

  PERFORM support_log_activity(p_case_id, v_staff.id, 'assigned',
    jsonb_build_object('from', v_case.assignee_id, 'to', p_assignee_id));

  PERFORM support_emit_event(v_case.business_id, 'SupportCaseAssigned', p_case_id, v_staff.id,
    jsonb_build_object('assignee_id', p_assignee_id));

  IF p_assignee_id IS NOT NULL AND p_assignee_id <> v_staff.id THEN
    PERFORM support_notify_staff(v_case.business_id, p_assignee_id,
      'Case ' || COALESCE(v_case.ticket_number, '') || ' assigned to you',
      v_case.subject, p_case_id);
  END IF;

  RETURN jsonb_build_object('ok', true, 'assignee_id', p_assignee_id);
END
$fn$;

CREATE OR REPLACE FUNCTION public.support_case_escalate(
  p_case_id uuid,
  p_reason text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_case tickets;
  v_staff record;
BEGIN
  SELECT * INTO v_case FROM tickets WHERE id = p_case_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Case not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_staff FROM get_current_staff()
  WHERE business_id = v_case.business_id LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Not a member of this business' USING ERRCODE = '42501';
  END IF;

  UPDATE tickets
  SET priority = 'urgent', escalated_at = COALESCE(escalated_at, now()),
      escalation_reason = COALESCE(NULLIF(btrim(COALESCE(p_reason, '')), ''), escalation_reason)
  WHERE id = p_case_id;
  PERFORM support_apply_sla(p_case_id);

  PERFORM support_log_activity(p_case_id, v_staff.id, 'escalated',
    jsonb_build_object('reason', p_reason, 'from_priority', v_case.priority));

  PERFORM support_emit_event(v_case.business_id, 'SupportCaseEscalated', p_case_id, v_staff.id,
    jsonb_build_object('reason', p_reason));

  PERFORM support_notify_roles(v_case.business_id, ARRAY['owner','admin','manager'],
    'Case escalated: ' || COALESCE(v_case.ticket_number, ''),
    COALESCE(p_reason, v_case.subject), p_case_id, 'high');

  RETURN jsonb_build_object('ok', true, 'priority', 'urgent');
END
$fn$;

-- ---------------------------------------------------------------------------
-- 5. Board and detail read models
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.support_case_board(
  p_business_id uuid,
  p_limit integer DEFAULT 200
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_statuses jsonb;
  v_priorities jsonb;
  v_cases jsonb;
  v_counts jsonb;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM get_current_staff() cs WHERE cs.business_id = p_business_id) THEN
    RAISE EXCEPTION 'Not a member of this business' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
      'key', s.status_key, 'label', s.label, 'category', s.category,
      'sort_order', s.sort_order, 'is_terminal', s.is_terminal)
      ORDER BY s.sort_order), '[]'::jsonb)
  INTO v_statuses
  FROM support_case_statuses s
  WHERE s.business_id = p_business_id;

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
      'key', p.priority_key, 'label', p.label, 'weight', p.weight)
      ORDER BY p.weight DESC), '[]'::jsonb)
  INTO v_priorities
  FROM support_case_priorities p
  WHERE p.business_id = p_business_id;

  SELECT COALESCE(jsonb_agg(to_jsonb(c) ORDER BY c.priority_weight DESC, c.updated_at DESC), '[]'::jsonb)
  INTO v_cases
  FROM (
    SELECT t.id, t.ticket_number, t.subject, t.status, t.priority,
           COALESCE(pr.weight, 0) AS priority_weight,
           t.source, t.category, t.customer_name, t.customer_email, t.contact_id,
           ct.name AS contact_name, ct.email AS contact_email, ct.company AS contact_company,
           t.assignee_id, COALESCE(st.full_name, st.name) AS assignee_name,
           t.created_at, t.updated_at, t.first_response_at, t.first_response_due_at,
           t.resolution_due_at, t.resolved_at, t.closed_at, t.journey_stage_key,
           t.escalated_at, t.satisfaction_rating,
           support_sla_state(t.created_at, t.resolved_at, t.resolution_due_at) AS sla_state,
           support_first_response_state(t.created_at, t.first_response_at,
             t.first_response_due_at) AS first_response_state,
           (SELECT count(*) FROM ticket_replies r WHERE r.ticket_id = t.id) AS reply_count,
           (SELECT count(*) FROM support_case_steps sp WHERE sp.case_id = t.id
              AND sp.status = 'completed') AS steps_completed,
           (SELECT count(*) FROM support_case_steps sp WHERE sp.case_id = t.id) AS steps_total
    FROM tickets t
    LEFT JOIN support_case_priorities pr
      ON pr.business_id = t.business_id AND pr.priority_key = t.priority
    LEFT JOIN contacts ct ON ct.id = t.contact_id AND ct.business_id = t.business_id
    LEFT JOIN staff st ON st.id = t.assignee_id AND st.business_id = t.business_id
    WHERE t.business_id = p_business_id
    ORDER BY t.updated_at DESC
    LIMIT GREATEST(1, LEAST(COALESCE(p_limit, 200), 1000))
  ) c;

  SELECT jsonb_build_object(
      'total', count(*),
      'open', count(*) FILTER (WHERE s.category = 'open'),
      'active', count(*) FILTER (WHERE s.category = 'active'),
      'waiting', count(*) FILTER (WHERE s.category = 'waiting'),
      'resolved', count(*) FILTER (WHERE s.category IN ('resolved','closed')),
      'breached', count(*) FILTER (
        WHERE support_sla_state(t.created_at, t.resolved_at, t.resolution_due_at) = 'breached'),
      'at_risk', count(*) FILTER (
        WHERE support_sla_state(t.created_at, t.resolved_at, t.resolution_due_at) = 'at_risk'),
      'unassigned', count(*) FILTER (WHERE t.assignee_id IS NULL)
    )
  INTO v_counts
  FROM tickets t
  LEFT JOIN support_case_statuses s
    ON s.business_id = t.business_id AND s.status_key = t.status
  WHERE t.business_id = p_business_id;

  RETURN jsonb_build_object(
    'statuses', v_statuses,
    'priorities', v_priorities,
    'cases', v_cases,
    'counts', v_counts
  );
END
$fn$;

CREATE OR REPLACE FUNCTION public.support_case_detail(p_case_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_case tickets;
BEGIN
  SELECT * INTO v_case FROM tickets WHERE id = p_case_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Case not found' USING ERRCODE = 'P0002';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM get_current_staff() cs WHERE cs.business_id = v_case.business_id) THEN
    RAISE EXCEPTION 'Not a member of this business' USING ERRCODE = '42501';
  END IF;

  RETURN jsonb_build_object(
    'case', to_jsonb(v_case),
    'contact', (SELECT jsonb_build_object('id', c.id, 'name', c.name, 'email', c.email,
                                          'phone', c.phone, 'company', c.company)
                FROM contacts c WHERE c.id = v_case.contact_id
                  AND c.business_id = v_case.business_id),
    'assignee_name', (SELECT COALESCE(st.full_name, st.name) FROM staff st
                      WHERE st.id = v_case.assignee_id
                        AND st.business_id = v_case.business_id),
    'sla_state', support_sla_state(v_case.created_at, v_case.resolved_at, v_case.resolution_due_at),
    'first_response_state', support_first_response_state(v_case.created_at, v_case.first_response_at,
                                                          v_case.first_response_due_at),
    'replies', (SELECT COALESCE(jsonb_agg(to_jsonb(r) ORDER BY r.created_at), '[]'::jsonb)
                FROM ticket_replies r WHERE r.ticket_id = p_case_id),
    'activity', (SELECT COALESCE(jsonb_agg(to_jsonb(a) ORDER BY a.created_at DESC), '[]'::jsonb)
                 FROM ticket_activity a WHERE a.ticket_id = p_case_id),
    'journey', (SELECT COALESCE(jsonb_agg(to_jsonb(sp) ORDER BY sp.sort_order), '[]'::jsonb)
                FROM support_case_steps sp WHERE sp.case_id = p_case_id),
    'suggestions', (SELECT COALESCE(jsonb_agg(to_jsonb(sg) ORDER BY sg.created_at DESC), '[]'::jsonb)
                    FROM support_ai_suggestions sg WHERE sg.case_id = p_case_id
                      AND sg.status = 'proposed')
  );
END
$fn$;

-- ---------------------------------------------------------------------------
-- 6. Customer journey
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.support_case_journey(p_case_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_case tickets;
BEGIN
  SELECT * INTO v_case FROM tickets WHERE id = p_case_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Case not found' USING ERRCODE = 'P0002';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM get_current_staff() cs WHERE cs.business_id = v_case.business_id) THEN
    RAISE EXCEPTION 'Not a member of this business' USING ERRCODE = '42501';
  END IF;

  RETURN jsonb_build_object(
    'case_id', p_case_id,
    'current_stage', v_case.journey_stage_key,
    'steps', (SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id', sp.id, 'stage_key', sp.stage_key, 'sort_order', sp.sort_order,
        'status', sp.status, 'assignee_id', sp.assignee_id,
        'assignee_name', COALESCE(st.full_name, st.name),
        'due_at', sp.due_at, 'started_at', sp.started_at, 'completed_at', sp.completed_at,
        'approval_required', sp.approval_required, 'approved_by', sp.approved_by,
        'approved_at', sp.approved_at, 'note', sp.note,
        'overdue', (sp.due_at IS NOT NULL AND sp.completed_at IS NULL AND now() > sp.due_at))
        ORDER BY sp.sort_order), '[]'::jsonb)
      FROM support_case_steps sp
      LEFT JOIN staff st ON st.id = sp.assignee_id AND st.business_id = sp.business_id
      WHERE sp.case_id = p_case_id)
  );
END
$fn$;

CREATE OR REPLACE FUNCTION public.support_case_advance_stage(
  p_case_id uuid,
  p_stage_key text,
  p_approve boolean DEFAULT false,
  p_note text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_case tickets;
  v_staff record;
  v_step support_case_steps;
  v_next support_case_steps;
BEGIN
  SELECT * INTO v_case FROM tickets WHERE id = p_case_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Case not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_staff FROM get_current_staff()
  WHERE business_id = v_case.business_id LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Not a member of this business' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_step FROM support_case_steps
  WHERE case_id = p_case_id AND stage_key = p_stage_key
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Journey stage "%" does not exist on this case', p_stage_key
      USING ERRCODE = 'P0002';
  END IF;

  IF v_step.status = 'completed' THEN
    RETURN jsonb_build_object('ok', true, 'already_completed', true, 'stage_key', p_stage_key);
  END IF;

  IF v_step.status <> 'active' THEN
    RAISE EXCEPTION 'Only the active journey step can be completed'
      USING ERRCODE = '22023';
  END IF;

  IF v_step.approval_required AND NOT p_approve THEN
    RETURN jsonb_build_object('ok', false, 'approval_required', true,
                              'stage_key', p_stage_key,
                              'message', 'This stage is consequential and needs a manager to approve it.');
  END IF;

  IF v_step.approval_required AND p_approve
     AND v_staff.role NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Only an owner, admin or manager may approve this stage'
      USING ERRCODE = '42501';
  END IF;

  UPDATE support_case_steps
  SET status = 'completed',
      completed_at = now(),
      note = COALESCE(NULLIF(btrim(COALESCE(p_note, '')), ''), note),
      approved_by = CASE WHEN p_approve THEN v_staff.id ELSE approved_by END,
      approved_at = CASE WHEN p_approve THEN now() ELSE approved_at END
  WHERE id = v_step.id;

  UPDATE support_case_steps
  SET status = 'pending', started_at = NULL
  WHERE case_id = p_case_id AND status = 'active' AND id <> v_step.id;

  SELECT * INTO v_next FROM support_case_steps
  WHERE case_id = p_case_id AND sort_order > v_step.sort_order AND status <> 'completed'
  ORDER BY sort_order LIMIT 1;

  IF v_next.id IS NOT NULL THEN
    UPDATE support_case_steps
    SET status = 'active', started_at = COALESCE(started_at, now())
    WHERE id = v_next.id;
  END IF;

  UPDATE tickets
  SET journey_stage_key = COALESCE(v_next.stage_key, v_step.stage_key)
  WHERE id = p_case_id;

  PERFORM support_log_activity(p_case_id, v_staff.id, 'stage_advanced',
    jsonb_build_object('stage', p_stage_key, 'next_stage', v_next.stage_key,
                       'approved', p_approve, 'note', p_note));

  PERFORM support_emit_event(v_case.business_id, 'SupportCaseStageAdvanced', p_case_id, v_staff.id,
    jsonb_build_object('stage', p_stage_key, 'next_stage', v_next.stage_key, 'approved', p_approve));

  RETURN jsonb_build_object('ok', true, 'stage_key', p_stage_key,
                            'next_stage', v_next.stage_key,
                            'completed', true, 'approved', p_approve);
END
$fn$;

-- ---------------------------------------------------------------------------
-- 7. Cross-module links and work creation
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.support_case_link(
  p_case_id uuid,
  p_entity_type text,
  p_entity_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_case tickets;
  v_staff record;
  v_exists boolean := false;
BEGIN
  SELECT * INTO v_case FROM tickets WHERE id = p_case_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Case not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_staff FROM get_current_staff()
  WHERE business_id = v_case.business_id LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Not a member of this business' USING ERRCODE = '42501';
  END IF;

  IF p_entity_type = 'contact' THEN
    SELECT EXISTS (SELECT 1 FROM contacts WHERE id = p_entity_id AND business_id = v_case.business_id) INTO v_exists;
    IF v_exists THEN UPDATE tickets SET contact_id = p_entity_id, customer_id = p_entity_id WHERE id = p_case_id; END IF;
  ELSIF p_entity_type = 'deal' THEN
    SELECT EXISTS (SELECT 1 FROM deals WHERE id = p_entity_id AND business_id = v_case.business_id) INTO v_exists;
    IF v_exists THEN UPDATE tickets SET deal_id = p_entity_id WHERE id = p_case_id; END IF;
  ELSIF p_entity_type = 'invoice' THEN
    SELECT EXISTS (SELECT 1 FROM invoices WHERE id = p_entity_id AND business_id = v_case.business_id) INTO v_exists;
    IF v_exists THEN UPDATE tickets SET invoice_id = p_entity_id WHERE id = p_case_id; END IF;
  ELSIF p_entity_type = 'task' THEN
    SELECT EXISTS (SELECT 1 FROM tasks WHERE id = p_entity_id AND business_id = v_case.business_id) INTO v_exists;
    IF v_exists THEN UPDATE tickets SET task_id = p_entity_id WHERE id = p_case_id; END IF;
  ELSIF p_entity_type = 'conversation' THEN
    SELECT EXISTS (SELECT 1 FROM chat_conversations WHERE id = p_entity_id AND business_id = v_case.business_id) INTO v_exists;
    IF v_exists THEN UPDATE tickets SET conversation_id = p_entity_id WHERE id = p_case_id; END IF;
  ELSIF p_entity_type = 'project' THEN
    SELECT EXISTS (SELECT 1 FROM projects WHERE id = p_entity_id AND business_id = v_case.business_id) INTO v_exists;
    IF v_exists THEN UPDATE tickets SET project_id = p_entity_id WHERE id = p_case_id; END IF;
  ELSE
    RAISE EXCEPTION 'Unsupported entity type "%"', p_entity_type USING ERRCODE = '22023';
  END IF;

  IF NOT v_exists THEN
    RAISE EXCEPTION 'That % does not belong to this business', p_entity_type USING ERRCODE = '42501';
  END IF;

  INSERT INTO entity_relationships
    (business_id, source_type, source_id, relationship, target_type, target_id,
     origin, confidence, metadata)
  VALUES
    (v_case.business_id, 'ticket', p_case_id, 'relates_to', p_entity_type, p_entity_id,
     'explicit', 1.0, '{}'::jsonb)
  ON CONFLICT (business_id, source_type, source_id, relationship, target_type, target_id)
  DO NOTHING;

  PERFORM support_log_activity(p_case_id, v_staff.id, 'linked',
    jsonb_build_object('entity_type', p_entity_type, 'entity_id', p_entity_id));

  RETURN jsonb_build_object('ok', true, 'entity_type', p_entity_type, 'entity_id', p_entity_id);
END
$fn$;

CREATE OR REPLACE FUNCTION public.support_case_create_task(
  p_case_id uuid,
  p_title text DEFAULT NULL,
  p_assignee_id uuid DEFAULT NULL,
  p_due_date date DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_case tickets;
  v_staff record;
  v_assignee record;
  v_task tasks;
  v_task_priority text;
BEGIN
  SELECT * INTO v_case FROM tickets WHERE id = p_case_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Case not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_staff FROM get_current_staff()
  WHERE business_id = v_case.business_id LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Not a member of this business' USING ERRCODE = '42501';
  END IF;

  IF p_assignee_id IS NOT NULL THEN
    SELECT * INTO v_assignee FROM staff
    WHERE id = p_assignee_id AND business_id = v_case.business_id AND COALESCE(active, true);
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Assignee is not an active member of this business' USING ERRCODE = '42501';
    END IF;
  END IF;

  SELECT CASE
           WHEN p.weight >= 4 THEN 'urgent'
           WHEN p.weight >= 3 THEN 'high'
           WHEN p.weight >= 2 THEN 'medium'
           ELSE 'low'
         END
    INTO v_task_priority
  FROM support_case_priorities p
  WHERE p.business_id = v_case.business_id AND p.priority_key = v_case.priority;
  v_task_priority := COALESCE(v_task_priority, 'medium');

  INSERT INTO tasks (business_id, title, description, status, priority, assignee_id,
                     due_date, created_by)
  VALUES (v_case.business_id,
          COALESCE(NULLIF(btrim(COALESCE(p_title, '')), ''),
                   'Follow up: ' || v_case.subject),
          'Support case ' || COALESCE(v_case.ticket_number, v_case.id::text) ||
            E'\n\n' || COALESCE(v_case.description, ''),
          'todo', v_task_priority,
          COALESCE(p_assignee_id, v_case.assignee_id, v_staff.id),
          p_due_date, v_staff.id)
  RETURNING * INTO v_task;

  UPDATE tickets SET task_id = v_task.id WHERE id = p_case_id;

  INSERT INTO entity_relationships
    (business_id, source_type, source_id, relationship, target_type, target_id,
     origin, confidence, metadata)
  VALUES
    (v_case.business_id, 'ticket', p_case_id, 'follow_up_task', 'task', v_task.id,
     'explicit', 1.0, '{}'::jsonb)
  ON CONFLICT (business_id, source_type, source_id, relationship, target_type, target_id)
  DO NOTHING;

  PERFORM support_log_activity(p_case_id, v_staff.id, 'task_created',
    jsonb_build_object('task_id', v_task.id, 'title', v_task.title));

  PERFORM support_emit_event(v_case.business_id, 'SupportCaseTaskCreated', p_case_id, v_staff.id,
    jsonb_build_object('task_id', v_task.id));

  RETURN jsonb_build_object('ok', true, 'task_id', v_task.id, 'title', v_task.title);
END
$fn$;

-- ---------------------------------------------------------------------------
-- 8. Configuration RPCs (owner/admin)
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.support_case_config(p_business_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM get_current_staff() cs WHERE cs.business_id = p_business_id) THEN
    RAISE EXCEPTION 'Not a member of this business' USING ERRCODE = '42501';
  END IF;

  RETURN jsonb_build_object(
    'statuses', (SELECT COALESCE(jsonb_agg(
                   to_jsonb(s) || jsonb_build_object('key', s.status_key)
                   ORDER BY s.sort_order), '[]'::jsonb)
                 FROM support_case_statuses s WHERE s.business_id = p_business_id),
    'priorities', (SELECT COALESCE(jsonb_agg(
                   to_jsonb(p) || jsonb_build_object('key', p.priority_key)
                   ORDER BY p.weight DESC), '[]'::jsonb)
                   FROM support_case_priorities p WHERE p.business_id = p_business_id),
    'sla_policies', (SELECT COALESCE(jsonb_agg(to_jsonb(sl) ORDER BY sl.first_response_minutes), '[]'::jsonb)
                     FROM support_sla_policies sl WHERE sl.business_id = p_business_id),
    'journey_stages', (SELECT COALESCE(jsonb_agg(to_jsonb(js) ORDER BY js.sort_order), '[]'::jsonb)
                       FROM support_journey_stages js WHERE js.business_id = p_business_id)
  );
END
$fn$;

CREATE OR REPLACE FUNCTION public.support_upsert_status(
  p_business_id uuid,
  p_status_key text,
  p_label text,
  p_sort_order integer DEFAULT 0,
  p_category text DEFAULT 'open',
  p_is_terminal boolean DEFAULT false,
  p_is_default boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_staff record;
  v_key text;
BEGIN
  SELECT * INTO v_staff FROM get_current_staff()
  WHERE business_id = p_business_id LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Not a member of this business' USING ERRCODE = '42501';
  END IF;
  IF v_staff.role NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Only an owner or admin may configure case statuses' USING ERRCODE = '42501';
  END IF;

  v_key := lower(regexp_replace(btrim(COALESCE(p_status_key, '')), '[^a-zA-Z0-9_]+', '_', 'g'));
  IF v_key = '' THEN
    RAISE EXCEPTION 'A status key is required' USING ERRCODE = '22023';
  END IF;
  IF p_category NOT IN ('open','active','waiting','resolved','closed') THEN
    RAISE EXCEPTION 'Unknown status category "%"', p_category USING ERRCODE = '22023';
  END IF;

  IF p_is_default THEN
    UPDATE support_case_statuses SET is_default = false WHERE business_id = p_business_id;
  END IF;

  INSERT INTO support_case_statuses
    (business_id, status_key, label, sort_order, category, is_terminal, is_default)
  VALUES
    (p_business_id, v_key, COALESCE(NULLIF(btrim(p_label), ''), v_key),
     p_sort_order, p_category, p_is_terminal, p_is_default)
  ON CONFLICT (business_id, status_key) DO UPDATE
    SET label = EXCLUDED.label, sort_order = EXCLUDED.sort_order,
        category = EXCLUDED.category, is_terminal = EXCLUDED.is_terminal,
        is_default = EXCLUDED.is_default, updated_at = now();

  RETURN jsonb_build_object('ok', true, 'status_key', v_key);
END
$fn$;

CREATE OR REPLACE FUNCTION public.support_delete_status(
  p_business_id uuid,
  p_status_key text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_staff record;
BEGIN
  SELECT * INTO v_staff FROM get_current_staff()
  WHERE business_id = p_business_id LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Not a member of this business' USING ERRCODE = '42501';
  END IF;
  IF v_staff.role NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Only an owner or admin may configure case statuses' USING ERRCODE = '42501';
  END IF;
  IF EXISTS (
    SELECT 1 FROM support_case_statuses
    WHERE business_id = p_business_id AND status_key = p_status_key AND is_default
  ) THEN
    RAISE EXCEPTION 'The default status cannot be deleted; rename it instead' USING ERRCODE = '22023';
  END IF;
  IF EXISTS (SELECT 1 FROM tickets WHERE business_id = p_business_id AND status = p_status_key) THEN
    RAISE EXCEPTION 'That status is in use and cannot be deleted' USING ERRCODE = '22023';
  END IF;

  DELETE FROM support_case_statuses WHERE business_id = p_business_id AND status_key = p_status_key;
  RETURN jsonb_build_object('ok', true);
END
$fn$;

CREATE OR REPLACE FUNCTION public.support_upsert_priority(
  p_business_id uuid,
  p_priority_key text,
  p_label text,
  p_weight integer DEFAULT 0,
  p_is_default boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_staff record;
  v_key text;
BEGIN
  SELECT * INTO v_staff FROM get_current_staff()
  WHERE business_id = p_business_id LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Not a member of this business' USING ERRCODE = '42501';
  END IF;
  IF v_staff.role NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Only an owner or admin may configure case priorities' USING ERRCODE = '42501';
  END IF;

  v_key := lower(regexp_replace(btrim(COALESCE(p_priority_key, '')), '[^a-zA-Z0-9_]+', '_', 'g'));
  IF v_key = '' THEN
    RAISE EXCEPTION 'A priority key is required' USING ERRCODE = '22023';
  END IF;

  IF p_is_default THEN
    UPDATE support_case_priorities SET is_default = false WHERE business_id = p_business_id;
  END IF;

  INSERT INTO support_case_priorities
    (business_id, priority_key, label, weight, is_default)
  VALUES
    (p_business_id, v_key, COALESCE(NULLIF(btrim(p_label), ''), v_key), p_weight, p_is_default)
  ON CONFLICT (business_id, priority_key) DO UPDATE
    SET label = EXCLUDED.label, weight = EXCLUDED.weight,
        is_default = EXCLUDED.is_default, updated_at = now();

  RETURN jsonb_build_object('ok', true, 'priority_key', v_key);
END
$fn$;

CREATE OR REPLACE FUNCTION public.support_upsert_sla_policy(
  p_business_id uuid,
  p_name text,
  p_priority_key text,
  p_first_response_minutes integer,
  p_resolution_minutes integer,
  p_is_default boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_staff record;
BEGIN
  SELECT * INTO v_staff FROM get_current_staff()
  WHERE business_id = p_business_id LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Not a member of this business' USING ERRCODE = '42501';
  END IF;
  IF v_staff.role NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Only an owner or admin may configure SLA policies' USING ERRCODE = '42501';
  END IF;
  IF COALESCE(p_first_response_minutes, 0) <= 0 OR COALESCE(p_resolution_minutes, 0) <= 0 THEN
    RAISE EXCEPTION 'SLA minutes must be positive' USING ERRCODE = '22023';
  END IF;

  IF p_is_default THEN
    UPDATE support_sla_policies SET is_default = false WHERE business_id = p_business_id;
  END IF;

  INSERT INTO support_sla_policies
    (business_id, name, priority_key, first_response_minutes, resolution_minutes, is_default)
  VALUES
    (p_business_id, btrim(p_name), NULLIF(btrim(COALESCE(p_priority_key, '')), ''),
     p_first_response_minutes, p_resolution_minutes, p_is_default)
  ON CONFLICT (business_id, name) DO UPDATE
    SET priority_key = EXCLUDED.priority_key,
        first_response_minutes = EXCLUDED.first_response_minutes,
        resolution_minutes = EXCLUDED.resolution_minutes,
        is_default = EXCLUDED.is_default, updated_at = now();

  RETURN jsonb_build_object('ok', true);
END
$fn$;

CREATE OR REPLACE FUNCTION public.support_upsert_journey_stage(
  p_business_id uuid,
  p_stage_key text,
  p_label text,
  p_sort_order integer DEFAULT 0,
  p_owner_role text DEFAULT 'staff',
  p_requires_approval boolean DEFAULT false,
  p_is_terminal boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_staff record;
  v_key text;
BEGIN
  SELECT * INTO v_staff FROM get_current_staff()
  WHERE business_id = p_business_id LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Not a member of this business' USING ERRCODE = '42501';
  END IF;
  IF v_staff.role NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Only an owner or admin may configure the customer journey' USING ERRCODE = '42501';
  END IF;
  IF p_owner_role NOT IN ('owner','admin','manager','team_lead','staff') THEN
    RAISE EXCEPTION 'Unknown owner role "%"', p_owner_role USING ERRCODE = '22023';
  END IF;

  v_key := lower(regexp_replace(btrim(COALESCE(p_stage_key, '')), '[^a-zA-Z0-9_]+', '_', 'g'));
  IF v_key = '' THEN
    RAISE EXCEPTION 'A stage key is required' USING ERRCODE = '22023';
  END IF;

  INSERT INTO support_journey_stages
    (business_id, stage_key, label, sort_order, owner_role, requires_approval, is_terminal)
  VALUES
    (p_business_id, v_key, COALESCE(NULLIF(btrim(p_label), ''), v_key),
     p_sort_order, p_owner_role, p_requires_approval, p_is_terminal)
  ON CONFLICT (business_id, stage_key) DO UPDATE
    SET label = EXCLUDED.label, sort_order = EXCLUDED.sort_order,
        owner_role = EXCLUDED.owner_role, requires_approval = EXCLUDED.requires_approval,
        is_terminal = EXCLUDED.is_terminal, updated_at = now();

  RETURN jsonb_build_object('ok', true, 'stage_key', v_key);
END
$fn$;
-- ---------------------------------------------------------------------------
-- 9. Insights
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.support_insights(
  p_business_id uuid,
  p_days integer DEFAULT 30
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_days integer := GREATEST(1, LEAST(COALESCE(p_days, 30), 365));
  v_since timestamptz := now() - make_interval(days => GREATEST(1, LEAST(COALESCE(p_days, 30), 365)));
  v_result jsonb;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM get_current_staff() cs WHERE cs.business_id = p_business_id) THEN
    RAISE EXCEPTION 'Not a member of this business' USING ERRCODE = '42501';
  END IF;

  SELECT jsonb_build_object(
    'period_days', v_days,
    'totals', (
      SELECT jsonb_build_object(
        'total', count(*),
        'open', count(*) FILTER (WHERE s.category = 'open'),
        'active', count(*) FILTER (WHERE s.category = 'active'),
        'waiting', count(*) FILTER (WHERE s.category = 'waiting'),
        'resolved', count(*) FILTER (WHERE s.category = 'resolved'),
        'closed', count(*) FILTER (WHERE s.category = 'closed'))
      FROM tickets t
      LEFT JOIN support_case_statuses s
        ON s.business_id = t.business_id AND s.status_key = t.status
      WHERE t.business_id = p_business_id
    ),
    'first_response', (
      SELECT jsonb_build_object(
        'avg_minutes', round(avg(EXTRACT(EPOCH FROM (first_response_at - created_at)) / 60.0)::numeric, 1),
        'sample', count(*) FILTER (WHERE first_response_at IS NOT NULL),
        'due', count(*) FILTER (WHERE first_response_due_at IS NOT NULL),
        'breaches', count(*) FILTER (
          WHERE first_response_due_at IS NOT NULL
            AND ((first_response_at IS NOT NULL AND first_response_at > first_response_due_at)
              OR (first_response_at IS NULL AND now() > first_response_due_at))))
      FROM tickets
      WHERE business_id = p_business_id AND created_at >= v_since
    ),
    'resolution', (
      SELECT jsonb_build_object(
        'avg_minutes', round(avg(EXTRACT(EPOCH FROM (resolved_at - created_at)) / 60.0)::numeric, 1),
        'sample', count(*) FILTER (WHERE resolved_at IS NOT NULL),
        'resolved_in_period', count(*) FILTER (WHERE resolved_at >= v_since)
      )
      FROM tickets
      WHERE business_id = p_business_id
    ),
    'sla', (
      SELECT jsonb_build_object(
        'evaluated', count(*) FILTER (WHERE resolution_due_at IS NOT NULL),
        'met', count(*) FILTER (WHERE resolution_due_at IS NOT NULL
                                 AND resolved_at IS NOT NULL
                                 AND resolved_at <= resolution_due_at),
        'breached', count(*) FILTER (
          WHERE resolution_due_at IS NOT NULL
            AND ((resolved_at IS NOT NULL AND resolved_at > resolution_due_at)
              OR (resolved_at IS NULL AND now() > resolution_due_at))),
        'compliance_pct', CASE
          WHEN count(*) FILTER (WHERE resolution_due_at IS NOT NULL AND resolved_at IS NOT NULL) = 0
            THEN NULL
          ELSE round(100.0 * count(*) FILTER (
                 WHERE resolution_due_at IS NOT NULL AND resolved_at IS NOT NULL
                   AND resolved_at <= resolution_due_at)
               / count(*) FILTER (
                 WHERE resolution_due_at IS NOT NULL AND resolved_at IS NOT NULL), 1)
        END)
      FROM tickets
      WHERE business_id = p_business_id AND created_at >= v_since
    ),
    'team', (
      SELECT COALESCE(jsonb_agg(row_to_json(x)::jsonb ORDER BY x.open_cases DESC), '[]'::jsonb)
      FROM (
        SELECT COALESCE(st.full_name, st.name) AS name,
               t.assignee_id,
               count(*) FILTER (WHERE s.category IN ('open','active','waiting')) AS open_cases,
               count(*) FILTER (WHERE s.category IN ('resolved','closed')) AS resolved_cases,
               round((avg(EXTRACT(EPOCH FROM (t.resolved_at - t.created_at)) / 60.0)
                      FILTER (WHERE t.resolved_at IS NOT NULL))::numeric, 1) AS avg_resolution_minutes
        FROM tickets t
        LEFT JOIN staff st ON st.id = t.assignee_id AND st.business_id = t.business_id
        LEFT JOIN support_case_statuses s
          ON s.business_id = t.business_id AND s.status_key = t.status
        WHERE t.business_id = p_business_id
          AND t.assignee_id IS NOT NULL
          AND t.created_at >= v_since
        GROUP BY t.assignee_id, st.full_name, st.name
      ) x
    ),
    'trend', (
      SELECT COALESCE(jsonb_agg(row_to_json(d)::jsonb ORDER BY d.day), '[]'::jsonb)
      FROM (
        SELECT day::date AS day,
               (SELECT count(*) FROM tickets t
                 WHERE t.business_id = p_business_id AND t.created_at::date = day::date) AS opened,
               (SELECT count(*) FROM tickets t
                 WHERE t.business_id = p_business_id AND t.resolved_at::date = day::date) AS resolved
        FROM generate_series(v_since::date, now()::date, interval '1 day') day
      ) d
    ),
    'csat', (
      SELECT jsonb_build_object(
        'avg_rating', round(avg(satisfaction_rating)::numeric, 2),
        'responses', count(*))
      FROM tickets
      WHERE business_id = p_business_id
        AND satisfaction_rating IS NOT NULL
        AND created_at >= v_since
    ),
    'repeat_customers', (
      SELECT COALESCE(jsonb_agg(row_to_json(r)::jsonb ORDER BY r.cases DESC), '[]'::jsonb)
      FROM (
        SELECT COALESCE(contact_id::text, lower(COALESCE(customer_email, ''))) AS customer_key,
               max(customer_name) AS customer_name,
               count(*) AS cases
        FROM tickets
        WHERE business_id = p_business_id
          AND created_at >= v_since
          AND (contact_id IS NOT NULL OR customer_email IS NOT NULL)
        GROUP BY 1
        HAVING count(*) > 1
      ) r
    )
  ) INTO v_result;

  RETURN v_result;
END
$fn$;

-- ---------------------------------------------------------------------------
-- 10. AI-assisted suggestions (proposal-only)
-- ---------------------------------------------------------------------------
-- There is no external model call here. Suggestions are composed from the
-- verified, tenant-scoped case record and related rows, so every statement can
-- be traced to a fact. A suggestion NEVER mutates a case; a human must apply it
-- through support_apply_suggestion, which records who approved it.

CREATE OR REPLACE FUNCTION public.support_store_suggestion(
  p_business_id uuid,
  p_case_id uuid,
  p_kind text,
  p_title text,
  p_body text,
  p_evidence jsonb,
  p_action jsonb,
  p_confidence numeric,
  p_actor uuid
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_key text := p_case_id::text || ':' || p_kind || ':' || md5(COALESCE(p_body, ''));
BEGIN
  INSERT INTO support_ai_suggestions
    (business_id, case_id, kind, title, body, evidence, action, confidence,
     suggestion_key, proposed_by)
  VALUES
    (p_business_id, p_case_id, p_kind, p_title, p_body,
     COALESCE(p_evidence, '{}'::jsonb), COALESCE(p_action, '{}'::jsonb),
     p_confidence, v_key, p_actor)
  ON CONFLICT (business_id, suggestion_key) DO UPDATE
    SET body = EXCLUDED.body,
        evidence = EXCLUDED.evidence,
        action = EXCLUDED.action,
        confidence = EXCLUDED.confidence,
        created_at = now()
    WHERE support_ai_suggestions.status = 'proposed';
END
$fn$;

CREATE OR REPLACE FUNCTION public.support_ai_suggest(
  p_case_id uuid,
  p_kinds text[] DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_case tickets;
  v_staff record;
  v_tokens text[];
  v_patterns text[];
  v_reply_count integer;
  v_last_customer text;
  v_sla text;
  v_fr text;
  v_kb jsonb;
  v_kb_id uuid;
  v_kb_title text;
  v_prev_count integer;
  v_prev_numbers text[];
  v_assignee record;
  v_active_stage record;
  v_body text;
  v_evidence jsonb;
  v_action jsonb;
  v_conf numeric;
  v_result jsonb;
BEGIN
  SELECT * INTO v_case FROM tickets WHERE id = p_case_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Case not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_staff FROM get_current_staff()
  WHERE business_id = v_case.business_id LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Not a member of this business' USING ERRCODE = '42501';
  END IF;

  v_sla := support_sla_state(v_case.created_at, v_case.resolved_at, v_case.resolution_due_at);
  v_fr := support_first_response_state(v_case.created_at, v_case.first_response_at,
                                       v_case.first_response_due_at);

  SELECT count(*), (array_agg(content ORDER BY created_at DESC))[1]
    INTO v_reply_count, v_last_customer
  FROM ticket_replies
  WHERE ticket_id = p_case_id AND sender_type = 'customer';
  v_reply_count := COALESCE(v_reply_count, 0);

  v_tokens := ARRAY(
    SELECT DISTINCT tok
    FROM unnest(regexp_split_to_array(
      lower(COALESCE(v_case.subject, '') || ' ' || COALESCE(v_case.description, '')),
      '[^a-z0-9]+')) AS tok
    WHERE length(tok) >= 4
    LIMIT 8
  );
  v_patterns := ARRAY(SELECT '%' || tok || '%' FROM unnest(v_tokens) AS tok);

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
           'page_id', x.id, 'title', x.title, 'slug', x.slug, 'space', x.space_name)), '[]'::jsonb)
    INTO v_kb
  FROM (
    SELECT p.id, p.title, p.slug, ks.name AS space_name
    FROM kb_pages p
    JOIN kb_spaces ks ON ks.id = p.space_id
    WHERE ks.business_id = v_case.business_id
      AND p.is_published AND NOT p.is_archived
      AND cardinality(v_patterns) > 0
      AND (p.title ILIKE ANY(v_patterns) OR p.content::text ILIKE ANY(v_patterns))
    ORDER BY (p.title ILIKE ANY(v_patterns)) DESC, p.view_count DESC NULLS LAST
    LIMIT 3
  ) x;

  v_kb_id := (v_kb -> 0 ->> 'page_id')::uuid;
  v_kb_title := v_kb -> 0 ->> 'title';

  SELECT count(*), array_agg(ticket_number ORDER BY created_at DESC)
    INTO v_prev_count, v_prev_numbers
  FROM tickets
  WHERE business_id = v_case.business_id
    AND id <> v_case.id
    AND created_at >= now() - interval '90 days'
    AND ((v_case.contact_id IS NOT NULL AND contact_id = v_case.contact_id)
      OR (v_case.customer_email IS NOT NULL
          AND lower(COALESCE(customer_email, '')) = lower(v_case.customer_email)));
  v_prev_count := COALESCE(v_prev_count, 0);

  SELECT * INTO v_assignee FROM staff
  WHERE id = v_case.assignee_id AND business_id = v_case.business_id;
  SELECT * INTO v_active_stage FROM support_case_steps
  WHERE case_id = p_case_id AND status = 'active'
  ORDER BY sort_order LIMIT 1;

  IF p_kinds IS NULL OR 'summary' = ANY(p_kinds) THEN
    v_body := 'Case ' || COALESCE(v_case.ticket_number, '(no number)') || ': ' || v_case.subject || '. '
      || COALESCE(NULLIF(v_case.description, ''), 'No description was recorded.') || ' '
      || 'Status ' || v_case.status || ', priority ' || v_case.priority || '. '
      || CASE WHEN v_reply_count > 0
              THEN v_reply_count || ' customer message(s); last: ' || left(COALESCE(v_last_customer, ''), 240)
              ELSE 'No customer replies yet.' END || ' '
      || 'Resolution clock: ' || v_sla || '; first response: ' || v_fr || '.';
    v_evidence := jsonb_build_object('status', v_case.status, 'priority', v_case.priority,
                                     'replies', v_reply_count, 'sla', v_sla,
                                     'first_response', v_fr);
    PERFORM support_store_suggestion(v_case.business_id, p_case_id, 'summary',
      'Case summary', v_body, v_evidence, '{}'::jsonb, 0.95, v_staff.id);
  END IF;

  IF (p_kinds IS NULL OR 'kb_recommendation' = ANY(p_kinds)) AND v_kb_id IS NOT NULL THEN
    v_body := 'Related knowledge: ' || (
      SELECT string_agg('"' || (item ->> 'title') || '" (' || COALESCE(item ->> 'space', 'Knowledge') || ')', ', ')
      FROM jsonb_array_elements(v_kb) AS item
    ) || '.';
    v_evidence := jsonb_build_object('matches', v_kb, 'tokens', to_jsonb(v_tokens));
    v_action := jsonb_build_object('type', 'link_kb', 'page_id', v_kb_id);
    PERFORM support_store_suggestion(v_case.business_id, p_case_id, 'kb_recommendation',
      'Knowledge that may help', v_body, v_evidence, v_action, 0.82, v_staff.id);
  END IF;

  IF p_kinds IS NULL OR 'reply' = ANY(p_kinds) THEN
    v_body := 'Hi ' || split_part(COALESCE(NULLIF(v_case.customer_name, ''), 'there'), ' ', 1) || ', '
      || 'thanks for flagging this. '
      || CASE WHEN v_kb_title IS NOT NULL
              THEN 'The guide "' || v_kb_title || '" may help while we review it. ' ELSE '' END
      || 'We have logged this as case ' || COALESCE(v_case.ticket_number, '') || ' and will update you'
      || CASE WHEN v_case.resolution_due_at IS NOT NULL
              THEN ' before ' || to_char(v_case.resolution_due_at, 'DD Mon YYYY HH24:MI') ELSE '' END
      || '.';
    v_evidence := jsonb_build_object('customer_name', v_case.customer_name,
                                     'kb_title', v_kb_title,
                                     'resolution_due_at', v_case.resolution_due_at);
    v_action := jsonb_build_object('type', 'draft_reply', 'text', v_body);
    PERFORM support_store_suggestion(v_case.business_id, p_case_id, 'reply',
      'Suggested reply', v_body, v_evidence, v_action, 0.7, v_staff.id);
  END IF;

  IF p_kinds IS NULL OR 'next_action' = ANY(p_kinds) THEN
    IF v_case.assignee_id IS NULL THEN
      SELECT s.* INTO v_assignee
      FROM staff s
      WHERE s.business_id = v_case.business_id AND COALESCE(s.active, true)
      ORDER BY (
        SELECT count(*) FROM tickets t
        WHERE t.business_id = v_case.business_id AND t.assignee_id = s.id
          AND t.status NOT IN ('resolved', 'closed')
      ) ASC, s.created_at ASC
      LIMIT 1;

      IF v_assignee.id IS NOT NULL THEN
        v_body := 'Assign this case to ' || COALESCE(v_assignee.full_name, v_assignee.name)
          || ' — they currently carry the lowest open-case load.';
        v_evidence := jsonb_build_object('open_cases', (
          SELECT count(*) FROM tickets t
          WHERE t.business_id = v_case.business_id AND t.assignee_id = v_assignee.id
            AND t.status NOT IN ('resolved', 'closed')));
        v_action := jsonb_build_object('type', 'assign', 'staff_id', v_assignee.id,
                                       'staff_name', COALESCE(v_assignee.full_name, v_assignee.name));
        PERFORM support_store_suggestion(v_case.business_id, p_case_id, 'next_action',
          'Next best action', v_body, v_evidence, v_action, 0.78, v_staff.id);
      END IF;
    ELSIF v_sla = 'breached' THEN
      v_body := 'Escalate now: the resolution clock has passed. The case is '
        || v_case.status || ' with priority ' || v_case.priority || '.';
      v_evidence := jsonb_build_object('sla_state', v_sla,
                                       'resolution_due_at', v_case.resolution_due_at);
      v_action := jsonb_build_object('type', 'escalate', 'reason', 'Resolution SLA breached');
      PERFORM support_store_suggestion(v_case.business_id, p_case_id, 'next_action',
        'Next best action', v_body, v_evidence, v_action, 0.86, v_staff.id);
    ELSIF v_active_stage.id IS NOT NULL THEN
      v_body := 'Advance the journey: complete "' || v_active_stage.stage_key
        || '" and move the case to the next stage.';
      v_evidence := jsonb_build_object('stage', v_active_stage.stage_key,
                                       'status', v_active_stage.status);
      v_action := jsonb_build_object('type', 'advance_stage', 'stage_key', v_active_stage.stage_key);
      PERFORM support_store_suggestion(v_case.business_id, p_case_id, 'next_action',
        'Next best action', v_body, v_evidence, v_action, 0.72, v_staff.id);
    ELSE
      v_body := 'Record an internal triage note naming the next owner and the information still needed.';
      v_evidence := jsonb_build_object('journey', 'complete');
      v_action := jsonb_build_object('type', 'internal_note',
        'text', 'Triage note: confirm the customer impact, the affected product, and the next owner.');
      PERFORM support_store_suggestion(v_case.business_id, p_case_id, 'next_action',
        'Next best action', v_body, v_evidence, v_action, 0.6, v_staff.id);
    END IF;
  END IF;

  IF (p_kinds IS NULL OR 'repeat_issue' = ANY(p_kinds)) AND v_prev_count > 0 THEN
    v_body := 'This customer has ' || v_prev_count
      || ' earlier case(s) in the last 90 days: '
      || array_to_string(v_prev_numbers[1:5], ', ') || '.';
    v_evidence := jsonb_build_object('previous_cases', v_prev_count,
                                     'case_numbers', to_jsonb(v_prev_numbers));
    v_action := jsonb_build_object('type', 'internal_note', 'text', v_body);
    PERFORM support_store_suggestion(v_case.business_id, p_case_id, 'repeat_issue',
      'Possible repeat issue', v_body, v_evidence, v_action, 0.85, v_staff.id);
  END IF;

  IF (p_kinds IS NULL OR 'escalation' = ANY(p_kinds))
     AND v_case.priority IN ('high', 'urgent')
     AND (v_sla IN ('at_risk', 'breached') OR v_case.status = 'waiting') THEN
    v_body := 'Escalation recommended: priority ' || v_case.priority
      || ', resolution clock ' || v_sla
      || CASE WHEN v_case.status = 'waiting' THEN ' and the case is waiting on the customer' ELSE '' END
      || '.';
    v_evidence := jsonb_build_object('priority', v_case.priority, 'sla_state', v_sla,
                                     'status', v_case.status);
    v_action := jsonb_build_object('type', 'escalate',
                                   'reason', 'Priority ' || v_case.priority || ' with SLA ' || v_sla);
    PERFORM support_store_suggestion(v_case.business_id, p_case_id, 'escalation',
      'Escalation recommended', v_body, v_evidence, v_action, 0.8, v_staff.id);
  END IF;

  SELECT COALESCE(jsonb_agg(to_jsonb(sg) ORDER BY sg.created_at DESC), '[]'::jsonb)
    INTO v_result
  FROM support_ai_suggestions sg
  WHERE sg.case_id = p_case_id
    AND sg.status = 'proposed'
    AND (p_kinds IS NULL OR sg.kind = ANY(p_kinds));

  RETURN v_result;
END
$fn$;

CREATE OR REPLACE FUNCTION public.support_apply_suggestion(p_suggestion_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_sg support_ai_suggestions;
  v_case tickets;
  v_staff record;
  v_actor record;
  v_type text;
  v_text text;
  v_result jsonb;
  v_stage_result jsonb;
  v_staff_id uuid;
  v_page_id uuid;
BEGIN
  SELECT * INTO v_sg FROM support_ai_suggestions WHERE id = p_suggestion_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Suggestion not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_case FROM tickets WHERE id = v_sg.case_id;
  SELECT * INTO v_staff FROM get_current_staff()
  WHERE business_id = v_case.business_id LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Not a member of this business' USING ERRCODE = '42501';
  END IF;

  IF v_sg.status = 'applied' THEN
    RETURN jsonb_build_object('ok', true, 'already_applied', true,
                              'suggestion_id', p_suggestion_id);
  END IF;

  IF v_sg.status <> 'proposed' THEN
    RAISE EXCEPTION 'This suggestion is no longer open' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_actor FROM staff WHERE id = v_staff.id;
  v_type := COALESCE(v_sg.action ->> 'type', 'internal_note');

  IF v_type = 'internal_note' OR v_type = 'draft_reply' THEN
    v_text := COALESCE(v_sg.action ->> 'text', v_sg.body);
    INSERT INTO ticket_replies(ticket_id, sender_type, sender_id, sender_name, content, is_internal)
    VALUES (v_case.id, 'staff', v_staff.id,
            COALESCE(v_actor.full_name, v_actor.name, 'Support'),
            v_text, v_type = 'internal_note');
    v_result := jsonb_build_object('ok', true, 'applied', v_type);

  ELSIF v_type = 'assign' THEN
    v_staff_id := (v_sg.action ->> 'staff_id')::uuid;
    PERFORM support_case_assign(v_case.id, v_staff_id);
    v_result := jsonb_build_object('ok', true, 'applied', 'assign', 'staff_id', v_staff_id);

  ELSIF v_type = 'set_priority' THEN
    IF v_staff.role NOT IN ('owner', 'admin', 'manager') THEN
      RAISE EXCEPTION 'Changing priority from a suggestion needs an owner, admin or manager'
        USING ERRCODE = '42501';
    END IF;
    UPDATE tickets SET priority = v_sg.action ->> 'priority' WHERE id = v_case.id;
    PERFORM support_apply_sla(v_case.id);
    v_result := jsonb_build_object('ok', true, 'applied', 'set_priority');

  ELSIF v_type = 'escalate' THEN
    IF v_staff.role NOT IN ('owner', 'admin', 'manager') THEN
      RAISE EXCEPTION 'Escalating from a suggestion needs an owner, admin or manager'
        USING ERRCODE = '42501';
    END IF;
    PERFORM support_case_escalate(v_case.id, v_sg.action ->> 'reason');
    v_result := jsonb_build_object('ok', true, 'applied', 'escalate');

  ELSIF v_type = 'advance_stage' THEN
    v_stage_result := support_case_advance_stage(
      v_case.id, v_sg.action ->> 'stage_key', false, 'Applied from a suggestion');
    IF NOT COALESCE((v_stage_result ->> 'ok')::boolean, false) THEN
      RETURN v_stage_result;
    END IF;
    v_result := jsonb_build_object('ok', true, 'applied', 'advance_stage');

  ELSIF v_type = 'link_kb' THEN
    v_page_id := (v_sg.action ->> 'page_id')::uuid;
    IF NOT EXISTS (
      SELECT 1 FROM kb_pages p
      JOIN kb_spaces ks ON ks.id = p.space_id
      WHERE p.id = v_page_id AND ks.business_id = v_case.business_id
    ) THEN
      RAISE EXCEPTION 'That knowledge page does not belong to this business' USING ERRCODE = '42501';
    END IF;
    INSERT INTO entity_relationships
      (business_id, source_type, source_id, relationship, target_type, target_id,
       origin, confidence, metadata)
    VALUES
      (v_case.business_id, 'ticket', v_case.id, 'references', 'kb_page', v_page_id,
       'explicit', 1.0, '{}'::jsonb)
    ON CONFLICT (business_id, source_type, source_id, relationship, target_type, target_id)
    DO NOTHING;
    v_result := jsonb_build_object('ok', true, 'applied', 'link_kb');

  ELSE
    RAISE EXCEPTION 'Unsupported suggestion action "%"', v_type USING ERRCODE = '22023';
  END IF;

  UPDATE support_ai_suggestions
  SET status = 'applied', applied_by = v_staff.id, applied_at = now()
  WHERE id = p_suggestion_id AND status = 'proposed';

  PERFORM support_log_activity(v_case.id, v_staff.id, 'suggestion_applied',
    jsonb_build_object('suggestion_id', p_suggestion_id, 'kind', v_sg.kind, 'action', v_type));

  PERFORM support_emit_event(v_case.business_id, 'SupportSuggestionApplied', v_case.id, v_staff.id,
    jsonb_build_object('suggestion_id', p_suggestion_id, 'kind', v_sg.kind, 'action', v_type));

  RETURN v_result || jsonb_build_object('suggestion_id', p_suggestion_id, 'kind', v_sg.kind);
END
$fn$;

CREATE OR REPLACE FUNCTION public.support_dismiss_suggestion(p_suggestion_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_sg support_ai_suggestions;
  v_case tickets;
  v_staff record;
BEGIN
  SELECT * INTO v_sg FROM support_ai_suggestions WHERE id = p_suggestion_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Suggestion not found' USING ERRCODE = 'P0002';
  END IF;
  SELECT * INTO v_case FROM tickets WHERE id = v_sg.case_id;
  SELECT * INTO v_staff FROM get_current_staff()
  WHERE business_id = v_case.business_id LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Not a member of this business' USING ERRCODE = '42501';
  END IF;

  UPDATE support_ai_suggestions
  SET status = 'dismissed', applied_by = v_staff.id, applied_at = now()
  WHERE id = p_suggestion_id AND status = 'proposed';

  RETURN jsonb_build_object('ok', true);
END
$fn$;

-- ---------------------------------------------------------------------------
-- 11. RLS, grants and backfill
-- ---------------------------------------------------------------------------

ALTER TABLE public.support_case_statuses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.support_case_priorities ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.support_sla_policies ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.support_journey_stages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.support_case_steps ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.support_ai_suggestions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS support_statuses_read ON public.support_case_statuses;
CREATE POLICY support_statuses_read ON public.support_case_statuses
  FOR SELECT USING (business_id IN (SELECT business_id FROM public.get_current_staff()));
DROP POLICY IF EXISTS support_statuses_manage ON public.support_case_statuses;
CREATE POLICY support_statuses_manage ON public.support_case_statuses
  FOR ALL
  USING (business_id IN (SELECT business_id FROM public.get_current_staff()
                         WHERE role IN ('owner','admin')))
  WITH CHECK (business_id IN (SELECT business_id FROM public.get_current_staff()
                              WHERE role IN ('owner','admin')));

DROP POLICY IF EXISTS support_priorities_read ON public.support_case_priorities;
CREATE POLICY support_priorities_read ON public.support_case_priorities
  FOR SELECT USING (business_id IN (SELECT business_id FROM public.get_current_staff()));
DROP POLICY IF EXISTS support_priorities_manage ON public.support_case_priorities;
CREATE POLICY support_priorities_manage ON public.support_case_priorities
  FOR ALL
  USING (business_id IN (SELECT business_id FROM public.get_current_staff()
                         WHERE role IN ('owner','admin')))
  WITH CHECK (business_id IN (SELECT business_id FROM public.get_current_staff()
                              WHERE role IN ('owner','admin')));

DROP POLICY IF EXISTS support_sla_read ON public.support_sla_policies;
CREATE POLICY support_sla_read ON public.support_sla_policies
  FOR SELECT USING (business_id IN (SELECT business_id FROM public.get_current_staff()));
DROP POLICY IF EXISTS support_sla_manage ON public.support_sla_policies;
CREATE POLICY support_sla_manage ON public.support_sla_policies
  FOR ALL
  USING (business_id IN (SELECT business_id FROM public.get_current_staff()
                         WHERE role IN ('owner','admin')))
  WITH CHECK (business_id IN (SELECT business_id FROM public.get_current_staff()
                              WHERE role IN ('owner','admin')));

DROP POLICY IF EXISTS support_stages_read ON public.support_journey_stages;
CREATE POLICY support_stages_read ON public.support_journey_stages
  FOR SELECT USING (business_id IN (SELECT business_id FROM public.get_current_staff()));
DROP POLICY IF EXISTS support_stages_manage ON public.support_journey_stages;
CREATE POLICY support_stages_manage ON public.support_journey_stages
  FOR ALL
  USING (business_id IN (SELECT business_id FROM public.get_current_staff()
                         WHERE role IN ('owner','admin')))
  WITH CHECK (business_id IN (SELECT business_id FROM public.get_current_staff()
                              WHERE role IN ('owner','admin')));

DROP POLICY IF EXISTS support_steps_read ON public.support_case_steps;
CREATE POLICY support_steps_read ON public.support_case_steps
  FOR SELECT USING (business_id IN (SELECT business_id FROM public.get_current_staff()));

DROP POLICY IF EXISTS support_suggestions_read ON public.support_ai_suggestions;
CREATE POLICY support_suggestions_read ON public.support_ai_suggestions
  FOR SELECT USING (business_id IN (SELECT business_id FROM public.get_current_staff()));

GRANT SELECT ON public.support_case_statuses TO authenticated;
GRANT SELECT ON public.support_case_priorities TO authenticated;
GRANT SELECT ON public.support_sla_policies TO authenticated;
GRANT SELECT ON public.support_journey_stages TO authenticated;
GRANT SELECT ON public.support_case_steps TO authenticated;
GRANT SELECT ON public.support_ai_suggestions TO authenticated;
GRANT USAGE, SELECT ON SEQUENCE public.support_case_number_seq TO authenticated;

-- Only the public case API is callable by a signed-in member. Internal helpers
-- (seeding, SLA application, activity, notifications, suggestion storage) are
-- called by the SECURITY DEFINER API as the owner; they must not be callable
-- directly, or a member could seed/notify/write another tenant by passing its
-- business id. The closure migration at the end of the chain re-asserts this
-- because 998_create_all_missing_tables.sql grants EXECUTE on every function.
-- service_role keeps EXECUTE on every support function for edge/cron use, but
-- the public RPCs are user-context APIs: get_current_staff() resolves through
-- auth.uid(), so a service_role call with no user JWT raises 42501. There is
-- no internal support caller today; a future one needs an explicit authorized
-- path rather than relying on service_role.
DO $supportgrants$
DECLARE
  r record;
  v_public text[] := ARRAY[
    'support_case_create','support_case_update','support_case_transition',
    'support_case_assign','support_case_escalate','support_case_board',
    'support_case_detail','support_case_journey','support_case_advance_stage',
    'support_case_link','support_case_create_task','support_case_config',
    'support_upsert_status','support_delete_status','support_upsert_priority',
    'support_upsert_sla_policy','support_upsert_journey_stage','support_insights',
    'support_ai_suggest','support_apply_suggestion','support_dismiss_suggestion'
  ];
BEGIN
  FOR r IN
    SELECT p.oid::regprocedure AS sig, p.proname AS name
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname LIKE 'support\_%' ESCAPE '\'
  LOOP
    EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated', r.sig);
    IF r.name = ANY(v_public) THEN
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated, service_role', r.sig);
    ELSE
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', r.sig);
    END IF;
  END LOOP;
END
$supportgrants$;

-- Seed every existing business and give every existing case an SLA clock and a
-- journey. New writes do this through the RPCs; the backfill keeps historical
-- rows honest instead of leaving them with a permanently "pending" clock.
DO $supportbackfill$
DECLARE
  r record;
BEGIN
  FOR r IN SELECT id FROM public.businesses LOOP
    PERFORM public.support_seed_defaults(r.id);
  END LOOP;

  -- Legacy rows keep the customer on `customer_id` and may have a NULL status
  -- or priority. Mirror the canonical contact link (only when the contact is
  -- real and belongs to the same business, so the new FK cannot be violated)
  -- and give every row a valid taxonomy value before the trigger is exercised.
  UPDATE public.tickets t
  SET contact_id = t.customer_id
  FROM public.contacts c
  WHERE t.contact_id IS NULL
    AND t.customer_id IS NOT NULL
    AND c.id = t.customer_id
    AND c.business_id = t.business_id;

  UPDATE public.tickets SET status = 'open' WHERE status IS NULL;
  UPDATE public.tickets SET priority = 'medium' WHERE priority IS NULL;

  FOR r IN SELECT id FROM public.tickets LOOP
    PERFORM public.support_apply_sla(r.id);
  END LOOP;

  INSERT INTO public.support_case_steps
    (business_id, case_id, stage_key, sort_order, status, assignee_id, due_at,
     approval_required, started_at)
  SELECT t.business_id, t.id, s.stage_key, s.sort_order,
         CASE WHEN s.sort_order = 0 THEN 'active' ELSE 'pending' END,
         t.assignee_id, t.resolution_due_at, s.requires_approval,
         CASE WHEN s.sort_order = 0 THEN now() ELSE NULL END
  FROM public.tickets t
  JOIN public.support_journey_stages s ON s.business_id = t.business_id
  WHERE t.status NOT IN ('resolved', 'closed')
  ON CONFLICT (case_id, stage_key) DO NOTHING;

  UPDATE public.tickets t
  SET journey_stage_key = (
    SELECT sp.stage_key FROM public.support_case_steps sp
    WHERE sp.case_id = t.id AND sp.status = 'active'
    ORDER BY sp.sort_order LIMIT 1
  )
  WHERE t.journey_stage_key IS NULL;
END
$supportbackfill$;

-- ---------------------------------------------------------------------------
-- 12. Repair the legacy ticket read helpers
-- ---------------------------------------------------------------------------
-- Both were SECURITY DEFINER and had no tenant predicate. `get_ticket_stats()`
-- aggregated every business in the database; `get_ticket_with_replies()` would
-- return any ticket id. They are re-declared with the caller's membership as
-- the boundary (same signatures, so no caller breaks).

CREATE OR REPLACE FUNCTION public.get_ticket_stats()
RETURNS TABLE (
  open_count bigint,
  in_progress_count bigint,
  resolved_count bigint,
  urgent_count bigint,
  avg_response_time interval
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
BEGIN
  RETURN QUERY
  SELECT
    COUNT(*) FILTER (WHERE status = 'open'),
    COUNT(*) FILTER (WHERE status = 'in_progress'),
    COUNT(*) FILTER (WHERE status IN ('resolved', 'closed')),
    COUNT(*) FILTER (WHERE priority = 'urgent' AND status NOT IN ('resolved', 'closed')),
    AVG(first_response_at - created_at) FILTER (WHERE first_response_at IS NOT NULL)
  FROM tickets
  WHERE business_id IN (SELECT business_id FROM get_current_staff());
END
$fn$;

CREATE OR REPLACE FUNCTION public.get_ticket_with_replies(p_ticket_id uuid)
RETURNS TABLE (
  ticket_id uuid,
  subject text,
  description text,
  status text,
  priority text,
  category text,
  customer_name text,
  customer_email text,
  assignee_id uuid,
  assignee_name text,
  created_at timestamptz,
  reply_id uuid,
  reply_sender_type text,
  reply_sender_name text,
  reply_content text,
  reply_is_internal boolean,
  reply_created_at timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
BEGIN
  RETURN QUERY
  SELECT
    t.id, t.subject, t.description, t.status, t.priority, t.category,
    t.customer_name, t.customer_email, t.assignee_id,
    COALESCE(a.full_name, a.name) AS assignee_name,
    t.created_at,
    r.id, r.sender_type, r.sender_name, r.content, r.is_internal, r.created_at
  FROM tickets t
  LEFT JOIN staff a ON a.id = t.assignee_id AND a.business_id = t.business_id
  LEFT JOIN ticket_replies r ON r.ticket_id = t.id
  WHERE t.id = p_ticket_id
    AND t.business_id IN (SELECT business_id FROM get_current_staff())
  ORDER BY r.created_at ASC NULLS FIRST;
END
$fn$;

CREATE OR REPLACE FUNCTION public.log_ticket_activity(
  p_ticket_id uuid,
  p_action text,
  p_details jsonb DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_staff_id uuid;
BEGIN
  SELECT cs.id INTO v_staff_id
  FROM get_current_staff() cs
  JOIN tickets t ON t.business_id = cs.business_id
  WHERE t.id = p_ticket_id
  LIMIT 1;

  IF v_staff_id IS NULL THEN
    RAISE EXCEPTION 'Not a member of this case''s business' USING ERRCODE = '42501';
  END IF;

  INSERT INTO ticket_activity (ticket_id, staff_id, action, details)
  VALUES (p_ticket_id, v_staff_id, p_action, p_details);
END
$fn$;

DO $legacygrants$
DECLARE
  r record;
BEGIN
  FOR r IN
    SELECT p.oid::regprocedure AS sig
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname IN ('get_ticket_stats', 'get_ticket_with_replies', 'log_ticket_activity')
  LOOP
    EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon', r.sig);
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated, service_role', r.sig);
  END LOOP;
END
$legacygrants$;

NOTIFY pgrst, 'reload schema';
