-- Restore business-graph event derivation and cover current CRM/project events.
-- Additive only: no source business records are changed. Historical graph edges
-- are rebuilt from already-recorded events using the idempotent link_entities RPC.
-- This migration is staged in the feature branch and has NOT been applied live.

CREATE OR REPLACE FUNCTION public.handler_derive_relationships(p_event_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions, auth, storage, pg_temp
AS $function$
DECLARE
  ev RECORD;
  v_deal_id UUID;
  v_invoice_id UUID;
  v_staff_id UUID;
  v_customer_id UUID;
  v_customer_confidence NUMERIC := 0.8;
  v_payment_id UUID;
  v_name TEXT;
  v_owner_id UUID;
  v_project_id UUID;
  v_assignee_id UUID;
BEGIN
  SELECT * INTO ev FROM public.business_events WHERE id = p_event_id;
  IF NOT FOUND THEN RETURN; END IF;

  BEGIN
    IF ev.event_type = 'DealWon' THEN
      SELECT id, owner_id INTO v_deal_id, v_owner_id
      FROM public.deals
      WHERE id = ev.entity_id AND business_id = ev.business_id;
      v_name := COALESCE(ev.payload->>'name', ev.payload->>'customer', ev.payload->>'client');

      IF v_deal_id IS NOT NULL THEN
        -- Prefer the direct contact.deal_id relationship; use a name match only
        -- as a lower-confidence fallback when the direct relation is absent.
        SELECT id INTO v_customer_id
        FROM public.contacts
        WHERE business_id = ev.business_id AND deal_id = v_deal_id
        ORDER BY updated_at DESC LIMIT 1;
        IF v_customer_id IS NOT NULL THEN
          v_customer_confidence := 1.0;
        ELSIF v_name IS NOT NULL THEN
          SELECT id INTO v_customer_id
          FROM public.contacts
          WHERE business_id = ev.business_id AND LOWER(name) = LOWER(v_name)
          ORDER BY updated_at DESC LIMIT 1;
          v_customer_confidence := 0.8;
        END IF;
        IF v_customer_id IS NOT NULL THEN
          PERFORM public.link_entities(ev.business_id, 'deal', v_deal_id, 'for_customer',
            'customer', v_customer_id, 'derived', v_customer_confidence,
            jsonb_build_object('source_event_id', ev.id, 'derivation', 'deal contact foreign key or exact name fallback'));
        END IF;
      END IF;

      IF v_deal_id IS NOT NULL THEN
        IF v_owner_id IS NOT NULL AND EXISTS (
          SELECT 1 FROM public.staff
          WHERE id = v_owner_id AND business_id = ev.business_id
        ) THEN
          PERFORM public.link_entities(ev.business_id, 'deal', v_deal_id, 'owned_by',
            'staff', v_owner_id, 'derived', 1.0,
            jsonb_build_object('source_event_id', ev.id, 'derivation', 'deal owner foreign key'));
        END IF;

        FOR v_invoice_id IN
          SELECT id FROM public.invoices
          WHERE business_id = ev.business_id AND deal_id = v_deal_id
        LOOP
          PERFORM public.link_entities(ev.business_id, 'deal', v_deal_id, 'created_invoice',
            'invoice', v_invoice_id, 'derived', 1.0,
            jsonb_build_object('source_event_id', ev.id, 'derivation', 'invoice deal foreign key'));
          IF v_customer_id IS NOT NULL THEN
            PERFORM public.link_entities(ev.business_id, 'invoice', v_invoice_id, 'for_customer',
              'customer', v_customer_id, 'derived', v_customer_confidence,
              jsonb_build_object('source_event_id', ev.id, 'derivation', 'invoice deal/customer chain'));
          END IF;
        END LOOP;
      END IF;

    ELSIF ev.event_type = 'PaymentReceived' THEN
      v_invoice_id := ev.entity_id;
      IF v_invoice_id IS NOT NULL THEN
        SELECT deal_id INTO v_deal_id
        FROM public.invoices
        WHERE id = v_invoice_id AND business_id = ev.business_id;
        IF v_deal_id IS NOT NULL THEN
          SELECT id INTO v_customer_id
          FROM public.contacts
          WHERE business_id = ev.business_id AND deal_id = v_deal_id
          ORDER BY updated_at DESC LIMIT 1;
          IF v_customer_id IS NOT NULL THEN
            PERFORM public.link_entities(ev.business_id, 'invoice', v_invoice_id, 'for_customer',
              'customer', v_customer_id, 'derived', 1.0,
              jsonb_build_object('source_event_id', ev.id, 'derivation', 'invoice deal/customer foreign-key chain'));
          END IF;
        END IF;
        FOR v_payment_id IN
          SELECT id FROM public.payments
          WHERE invoice_id = v_invoice_id AND business_id = ev.business_id
        LOOP
          PERFORM public.link_entities(ev.business_id, 'invoice', v_invoice_id, 'received_payment',
            'payment', v_payment_id, 'derived', 1.0,
            jsonb_build_object('source_event_id', ev.id, 'derivation', 'payment invoice foreign key'));
        END LOOP;
      END IF;

    ELSIF ev.event_type = 'EmployeeJoined' THEN
      v_staff_id := ev.entity_id;
      IF v_staff_id IS NOT NULL AND EXISTS (
        SELECT 1 FROM public.staff
        WHERE id = v_staff_id AND business_id = ev.business_id
      ) THEN
        PERFORM public.link_entities(ev.business_id, 'staff', v_staff_id, 'member_of',
          'business', ev.business_id, 'derived', 1.0,
          jsonb_build_object('source_event_id', ev.id, 'derivation', 'staff business membership'));
      END IF;

    ELSIF ev.event_type = 'lead_created' THEN
      IF ev.entity_id IS NOT NULL THEN
        SELECT assigned_to INTO v_owner_id
        FROM public.leads
        WHERE id = ev.entity_id AND business_id = ev.business_id;
        IF v_owner_id IS NOT NULL AND EXISTS (
          SELECT 1 FROM public.staff
          WHERE id = v_owner_id AND business_id = ev.business_id
        ) THEN
          PERFORM public.link_entities(ev.business_id, 'lead', ev.entity_id, 'assigned_to',
            'staff', v_owner_id, 'derived', 1.0,
            jsonb_build_object('source_event_id', ev.id, 'derivation', 'lead assigned_to foreign key'));
        END IF;
      END IF;

    ELSIF ev.event_type = 'task_created' THEN
      IF ev.entity_id IS NOT NULL THEN
        SELECT project_id, assignee_id INTO v_project_id, v_assignee_id
        FROM public.tasks
        WHERE id = ev.entity_id AND business_id = ev.business_id;
        IF v_project_id IS NOT NULL AND EXISTS (
          SELECT 1 FROM public.projects
          WHERE id = v_project_id AND business_id = ev.business_id
        ) THEN
          PERFORM public.link_entities(ev.business_id, 'task', ev.entity_id, 'belongs_to_project',
            'project', v_project_id, 'derived', 1.0,
            jsonb_build_object('source_event_id', ev.id, 'derivation', 'task project foreign key'));
        END IF;
        IF v_assignee_id IS NOT NULL AND EXISTS (
          SELECT 1 FROM public.staff
          WHERE id = v_assignee_id AND business_id = ev.business_id
        ) THEN
          PERFORM public.link_entities(ev.business_id, 'task', ev.entity_id, 'assigned_to',
            'staff', v_assignee_id, 'derived', 1.0,
            jsonb_build_object('source_event_id', ev.id, 'derivation', 'task assignee foreign key'));
        END IF;
      END IF;
    END IF;


  EXCEPTION WHEN OTHERS THEN
    UPDATE public.business_events
    SET processing_error = COALESCE(processing_error, '') ||
      ' derive_relationships: ' || SQLERRM || E'\\n'
    WHERE id = p_event_id;
  END;
END;
$function$;

-- The handler is internal to the event dispatcher, never a client RPC.
REVOKE ALL ON FUNCTION public.handler_derive_relationships(UUID)
  FROM PUBLIC, anon, authenticated;

WITH desired(event_type, run_order, description) AS (
  VALUES
    ('DealWon'::TEXT, 6, 'Derive deal, customer, owner and invoice graph edges'),
    ('PaymentReceived'::TEXT, 6, 'Derive invoice and payment graph edges'),
    ('EmployeeJoined'::TEXT, 6, 'Derive staff membership graph edge'),
    ('lead_created'::TEXT, 6, 'Derive lead assignment graph edge'),
    ('task_created'::TEXT, 6, 'Derive task project and assignee graph edges')
)
UPDATE public.business_event_handlers AS handler
SET run_order = desired.run_order,
    is_active = TRUE,
    description = desired.description
FROM desired
WHERE handler.event_type = desired.event_type
  AND handler.handler_fn = 'handler_derive_relationships';

-- The live registry has no unique (event_type, handler_fn) constraint. Remove
-- any pre-existing duplicates for this handler before inserting missing rows.
DELETE FROM public.business_event_handlers AS duplicate
USING public.business_event_handlers AS keeper
WHERE duplicate.handler_fn = 'handler_derive_relationships'
  AND keeper.handler_fn = duplicate.handler_fn
  AND keeper.event_type = duplicate.event_type
  AND duplicate.id > keeper.id;

WITH desired(event_type, run_order, description) AS (
  VALUES
    ('DealWon'::TEXT, 6, 'Derive deal, customer, owner and invoice graph edges'),
    ('PaymentReceived'::TEXT, 6, 'Derive invoice and payment graph edges'),
    ('EmployeeJoined'::TEXT, 6, 'Derive staff membership graph edge'),
    ('lead_created'::TEXT, 6, 'Derive lead assignment graph edge'),
    ('task_created'::TEXT, 6, 'Derive task project and assignee graph edges')
)
INSERT INTO public.business_event_handlers (event_type, handler_fn, run_order, is_active, description)
SELECT desired.event_type, 'handler_derive_relationships', desired.run_order, TRUE, desired.description
FROM desired
WHERE NOT EXISTS (
  SELECT 1
  FROM public.business_event_handlers AS existing
  WHERE existing.event_type = desired.event_type
    AND existing.handler_fn = 'handler_derive_relationships'
);

-- Bidirectional traversal is for graph exploration only. The older
-- business_relationships RPC remains the directed path used by existing
-- impact-analysis callers. This invoker RPC sees only rows allowed by RLS.
CREATE OR REPLACE FUNCTION public.business_relationships_bidirectional(
  p_business_id UUID,
  p_start_type TEXT,
  p_start_id UUID,
  p_max_depth INTEGER DEFAULT 3
)
RETURNS TABLE (
  entity_type TEXT,
  entity_id UUID,
  depth INTEGER,
  path TEXT[]
)
LANGUAGE SQL
STABLE
SECURITY INVOKER
SET search_path = pg_catalog, public
AS $function$
  WITH RECURSIVE authorized_business AS (
    SELECT business_id
    FROM public.get_current_staff()
    WHERE business_id = p_business_id
  ),
  walk(entity_type, entity_id, depth, path, visited) AS (
    SELECT
      p_start_type,
      p_start_id,
      0,
      ARRAY[p_start_type || ':' || p_start_id::TEXT],
      ARRAY[p_start_type || ':' || p_start_id::TEXT]
    FROM authorized_business

    UNION ALL

    SELECT
      CASE
        WHEN er.source_type = w.entity_type AND er.source_id = w.entity_id THEN er.target_type
        ELSE er.source_type
      END,
      CASE
        WHEN er.source_type = w.entity_type AND er.source_id = w.entity_id THEN er.target_id
        ELSE er.source_id
      END,
      w.depth + 1,
      w.path || CASE
        WHEN er.source_type = w.entity_type AND er.source_id = w.entity_id
          THEN er.relationship
        ELSE '← ' || er.relationship
      END || CASE
        WHEN er.source_type = w.entity_type AND er.source_id = w.entity_id
          THEN er.target_type || ':' || er.target_id::TEXT
        ELSE er.source_type || ':' || er.source_id::TEXT
      END,
      w.visited || CASE
        WHEN er.source_type = w.entity_type AND er.source_id = w.entity_id
          THEN er.target_type || ':' || er.target_id::TEXT
        ELSE er.source_type || ':' || er.source_id::TEXT
      END
    FROM walk w
    JOIN public.entity_relationships er
      ON er.business_id = p_business_id
     AND (
       (er.source_type = w.entity_type AND er.source_id = w.entity_id)
       OR (er.target_type = w.entity_type AND er.target_id = w.entity_id)
     )
    WHERE w.depth < LEAST(GREATEST(COALESCE(p_max_depth, 3), 1), 5)
      AND NOT ((
        CASE
          WHEN er.source_type = w.entity_type AND er.source_id = w.entity_id
            THEN er.target_type || ':' || er.target_id::TEXT
          ELSE er.source_type || ':' || er.source_id::TEXT
        END
      ) = ANY(w.visited))
  )
  SELECT DISTINCT entity_type, entity_id, depth, path
  FROM walk
  WHERE depth > 0
  ORDER BY depth, entity_type
  LIMIT 200;
$function$;

REVOKE ALL ON FUNCTION public.business_relationships_bidirectional(UUID, TEXT, UUID, INTEGER)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.business_relationships_bidirectional(UUID, TEXT, UUID, INTEGER)
  TO authenticated;
